#!/system/bin/sh
# 设置 SSH 登录密码：写入 password.conf 并立即生效
# 用法: setpass.sh '新密码'    （密码不含空格和引号）
CONF=/data/adb/f50ssh/password.conf

if [ -z "$1" ]; then
  echo "用法: setpass.sh '新密码'"
  echo "当前密码: $(grep '^PASSWORD=' $CONF 2>/dev/null | cut -d= -f2 | tr -d \'\")"
  exit 1
fi
case "$1" in *[\'\"\ ]*)
  echo "!! 密码不能包含空格、单引号或双引号"; exit 1 ;;
esac

mkdir -p /data/adb/f50ssh
printf "# SSH 登录密码（明文保存，可直接修改本行）\n# 修改后执行: sh /data/adb/modules/f50_ssh/service.sh restart\nPASSWORD='%s'\n" "$1" > "$CONF"
chmod 600 "$CONF"
sh /data/adb/modules/f50_ssh/service.sh restart
echo "完成！密码已更新为: $1（也可直接编辑 $CONF 查看/修改）"
