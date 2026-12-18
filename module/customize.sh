#!/sbin/sh
SKIPUNZIP=0

ui_print "==============================="
ui_print "  F50SSH  v1.0.2"
ui_print "==============================="

# Magisk 安装环境的 $ARCH 取值为 arm/arm64/x86/x64
if [ "$ARCH" != "arm64" ] && [ "$ARCH" != "aarch64" ]; then
  ui_print "! 当前架构: $ARCH，本模块仅支持 64位ARM"
  abort "! 架构不匹配"
fi
MODP="${MODPATH:-$MODDIR}"

ui_print "- 修正二进制权限 (755)"
chmod 755 "$MODP/bin/dropbear" "$MODP/bin/dropbearkey" \
          "$MODP/bin/dbclient" "$MODP/bin/scp" \
          "$MODP/bin/mkpasswd" "$MODP/bin/setpass.sh" 2>/dev/null

ui_print "- 生成主机密钥"
mkdir -p /data/adb/f50ssh
[ -f /data/adb/f50ssh/dropbear_ed25519_host_key ] || \
  "$MODP/bin/dropbearkey" -t ed25519 -f /data/adb/f50ssh/dropbear_ed25519_host_key >/dev/null 2>&1
[ -f /data/adb/f50ssh/dropbear_rsa_host_key ] || \
  "$MODP/bin/dropbearkey" -t rsa -s 2048 -f /data/adb/f50ssh/dropbear_rsa_host_key >/dev/null 2>&1

ui_print "- 初始化密码配置（默认密码 admin）"
if [ ! -f /data/adb/f50ssh/password.conf ]; then
  printf "# SSH 登录密码（明文保存，可直接修改本行）\n# 修改后执行: sh /data/adb/modules/f50_ssh/service.sh restart\nPASSWORD='admin'\n" > /data/adb/f50ssh/password.conf
fi
chmod 600 /data/adb/f50ssh/password.conf

# shells 白名单：dropbear 用 getusershell() 校验登录 shell，
# 本固件无 /etc/shells（回退内置名单只认 /bin/sh、/bin/csh），故 shell=/bin/sh
# 并预置白名单文件（同时含两个路径，兼容任意写法）
printf '/system/bin/sh\n/bin/sh\n' > /data/adb/f50ssh/shells
chmod 644 /data/adb/f50ssh/shells
mkdir -p "$MODP/system/etc"
printf '/system/bin/sh\n/bin/sh\n' > "$MODP/system/etc/shells"

# 生成 passwd overlay（默认密码 admin；重启后 magic mount 接管，service.sh 每次开机刷新）
HASH=$("$MODP/bin/mkpasswd" 'admin')
printf 'root:%s:0:0:root:/data/adb/f50ssh:/bin/sh\n' "$HASH" > /data/adb/f50ssh/passwd
chmod 644 /data/adb/f50ssh/passwd
cp /data/adb/f50ssh/passwd "$MODP/system/etc/passwd"

ui_print "- SSH 端口 : 2222    用户: root"
ui_print "- SSH 密码 : admin（改密码: setpass.sh '新密码'）"
ui_print "- 密码配置 : /data/adb/f50ssh/password.conf"
ui_print "- 网页终端 : 本模块不含（使用 UFI-TOOLS 自带 1146 端口）"
