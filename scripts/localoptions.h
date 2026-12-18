/* F50：让 root 会话能直接找到模块自带的 scp / dbclient。
 * dropbear 在 svr-chansession.c 里用编译期常量覆盖会话 PATH，
 * 所以只能在这里改，service.sh 里 export PATH 无效。
 * 目录由 module/service.sh 每次开机创建，uninstall.sh 的 rm -rf 统一清理。 */
#define DEFAULT_ROOT_PATH "/usr/sbin:/usr/bin:/sbin:/bin:/data/adb/f50ssh/bin"

/* 本模块不带 sftp-server，关闭 SFTP 子系统：
 * 否则客户端请求 subsystem sftp 时 dropbear 会去 exec 默认的
 * /usr/libexec/sftp-server，报出误导性的 "sh: ... inaccessible or not found"。
 * 关闭后客户端仍需 scp -O（传统 scp 协议）。 */
#define DROPBEAR_SFTPSERVER 0

/* 如需让设备上的 scp 作为客户端也能用，取消下一行注释（默认硬编码
 * /usr/bin/dbclient，Android 上不存在）。启用后需连带重编 scp。
 * #define DROPBEAR_PATH_SSH_PROGRAM "/data/adb/f50ssh/bin/dbclient" */
