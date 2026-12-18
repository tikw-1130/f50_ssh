# 在中兴随身WiFi固件上部署 dropbear 的问题记录

F50/U30 等中兴随身WiFi固件为裁剪版 Android，部分系统文件与常规设备不同。
本文按"现象 → 定位 → 原因 → 处理"记录部署 dropbear 时遇到的实际问题。

## 固件现状

- /etc/passwd 为 0 字节空文件，无任何用户行，getpwnam("root") 失败
- /etc/shells 不存在，getusershell() 回退内置名单 /bin/sh、/bin/csh
- UFI-TOOLS 的 RootShell 通过 socat unix socket 实现，不经过登录体系

## 问题 1：Magisk 安装环境的 $ARCH 取值

- 现象：安装时报架构不匹配
- 原因：customize.sh 的 $ARCH 取值为 arm/arm64/x86/x64；aarch64 是 uname -m 的输出
- 处理：`if [ "$ARCH" != "arm64" ] && [ "$ARCH" != "aarch64" ]`

## 问题 2：customize.sh 中 $MODDIR 为空

- 现象：安装成功，运行时全部二进制 Permission denied
- 原因：安装环境变量是 $MODPATH，$MODDIR 为空，chmod 作用于不存在的路径，
  错误被 2>/dev/null 隐藏；解包后文件无执行位
- 处理：`MODP="${MODPATH:-$MODDIR}"`，并在 service.sh 启动时补 chmod 755

## 问题 3：/etc/passwd 无 root 行

- 现象：getpwnam("root") 失败，任何认证方式都返回 nonexistent user
- 原因：固件 passwd 为空文件
- 处理：构造标准 root 行，通过 Magisk magic mount（模块 system/etc/passwd，
  重启生效）和 bind mount（运行时生效）覆盖 /etc/passwd

## 问题 4：重复执行密码设置后 passwd 变为空文件

- 现象：第二次设置密码后 /etc/passwd 视图为 0 字节
- 原因：overlay 挂载期间 `cp /etc/passwd dst` 的源与目标是同一 inode，
  cp 先截断再读取，自我清空
- 处理：先 umount 再复制；写入后校验含 root 行，失败不落盘；
  构造分支避免 `{ echo; grep -v; }` 组合——原始 passwd 为空时 grep -v
  返回退出码 1，会导致整组被判定失败

## 问题 5：authorized_keys 选项变更

- 现象：公钥通道不生效，启动参数中无对应选项
- 原因：dropbear 2026.95 的 authorized_keys 选项为 `-D <目录>`（读取
  `<目录>/authorized_keys`），旧版为 `-A <文件>`
- 处理：检测 usage 文本中的 authorized_keys 关键字后传 `-D`，旧版传 `-A`

## 问题 6：公钥严格模式的 home 权限链

- 现象：公钥被拒绝，release 版日志无任何提示（失败原因仅在 TRACE 中）
- 原因：checkpubkeyperms 从 authorized_keys 文件逐级向上检查目录权限
  （owner 为本人或 root，且不可组写），直到 home 目录为止。
  home 为 / 时检查会到达 /data（0771 system:system，组可写），判定失败
- 处理：root 行 home 设为模块目录（700 root），检查到 home 即停止

## 问题 7：getusershell() 白名单与进程内缓存

- 现象：checkusername 输出 no matching shell，全部认证方式被拒（含密码）
- 原因：dropbear 校验 pw_shell 必须在 getusershell() 列表中；列表读
  /etc/shells，不存在时回退内置名单 /bin/sh、/bin/csh。固件 passwd 中
  shell 为 /system/bin/sh 时两者均不满足。名单在每个 dropbear 进程
  首次调用时缓存，修改 /etc/shells 后需重启进程
- 处理：创建 /etc/shells（含 /system/bin/sh 与 /bin/sh），并重启 dropbear

## 问题 8：换密码后不生效

- 现象：重启后按原方式修改 /data/adb/f50ssh/passwd，视图不变
- 原因：重启后 /etc/passwd 的挂载源变为 Magisk magic mount 的模块内文件
  system/etc/passwd，旧副本与挂载源分离
- 处理：同时写挂载源与模块副本（双写），保持所有副本一致

## 问题 9：scp 报 `scp: inaccessible or not found`

- 现象：`scp -O -P 2222 文件 root@192.168.0.1:/data/local/tmp/` 报远端找不到 scp
- 原因：dropbear 在 `svr-chansession.c` 的 `execchild()` 里用**编译期常量**覆盖会话 PATH
  （`addnewvar("PATH", DEFAULT_ROOT_PATH)`，root 登录取 `DEFAULT_ROOT_PATH`，
  定义在 `src/default_options.h`）。它不继承 `service.sh` 的环境，`service.sh` 里
  `export PATH` 无效；而 `DEFAULT_ROOT_PATH` 里的 `/usr/sbin:/usr/bin:/sbin:/bin`
  全在只读 erofs 的 `/system` 下，运行时无法写入
- 处理：v1.0.1 用 `scripts/localoptions.h` 覆盖
  `#define DEFAULT_ROOT_PATH "/usr/sbin:/usr/bin:/sbin:/bin:/data/adb/f50ssh/bin"`
  重编 dropbear（`Makefile.in` 见到构建根目录的 `localoptions.h` 会自动加
  `-DLOCALOPTIONS_H_EXISTS`，`src/options.h` 先包含它再包含带 `#ifndef` 包装的
  `default_options_guard.h`，所以不需要 `#undef`）；`service.sh` 每次开机在
  `/data/adb/f50ssh/bin` 建 `scp` / `dbclient` 软链（失败回退复制）
- 验证：`ssh -p 2222 root@192.168.0.1 'echo $PATH; command -v scp'`
  期望 PATH 末尾含 `/data/adb/f50ssh/bin`、`command -v scp` 输出该目录下的 scp。
  注意：升级后必须 `service.sh restart`（或重启设备），`service.sh` 在旧进程存活时
  会直接 `exit 0`，不会替换成新二进制

## 问题 10：scp 报 `sftp-server: inaccessible or not found`

- 现象：不加 `-O` 时报 `sh: /usr/libexec/sftp-server: inaccessible or not found`
- 原因：OpenSSH 9+ 的 `scp` 默认走 SFTP 协议；dropbear 自身不提供 sftp-server，
  但 2026.95 默认编译了 `DROPBEAR_SFTPSERVER 1` + `SFTPSERVER_PATH "/usr/libexec/sftp-server"`，
  收到 subsystem `sftp` 时把命令替换成该路径再交给 `sh -c`，于是抛出误导性的 shell 报错
- 处理：v1.0.1 在 `localoptions.h` 里 `#define DROPBEAR_SFTPSERVER 0`，子系统请求直接失败，
  报错更干净；客户端**必须**用 `scp -O`（传统 scp 协议）。若日后随模块附带静态
  sftp-server，可改为覆盖 `SFTPSERVER_PATH` 指向它，届时 `scp` 免 `-O`、`sftp` 也可用

## 问题 11：卸载后的残留

- 现象：卸载模块后仍能看到 2222 端口放行规则、/etc/passwd 被覆盖、或 dropbear 进程还在
- 残留分两类：

  | 类别 | 具体项 | 清除方式 |
  |---|---|---|
  | 运行态（uninstall.sh 立即清） | dropbear 进程、bind mount 的 /etc/passwd、iptables 规则、/data/adb/f50ssh 全目录（含 password.conf、主机密钥、bin/ 软链） | 卸载脚本 |
  | boot 期 / 内核态（只能重启清） | Magisk magic mount 的 /system/etc/passwd、/system/etc/shells；`magiskpolicy --live` 注入的 SELinux 规则 | 重启 |

- 原因：
  - magic mount 在 boot 期建立，卸载/停用模块不会立即 umount
  - SELinux 策略规则只增不删，`magiskpolicy` 没有删除 allow 规则的语句，
    `--live` 写入的是内核内存策略，重启即失效
  - 手动 `rm -rf /data/adb/modules/f50_ssh` 会让 uninstall.sh 完全不执行；
    且此后 `readlink /proc/$p/exe` 变成 `... (deleted)`，按 exe 路径精确匹配的
    kill 也会失效
- 处理（v1.0.2）：
  - iptables 改用专用链 `F50SSH`（`INPUT` 里一条 `-p tcp -j F50SSH` 跳转，
    链内只 ACCEPT 配置端口 + `RETURN`），卸载时整链删除，与端口历史无关
  - 进程匹配兼容 `"$DB (deleted)"`
  - `service.sh` 每次开机生成 `/data/adb/f50ssh/cleanup.sh` 兜底脚本，
    模块目录被手删后仍可执行 `sh /data/adb/f50ssh/cleanup.sh` 自救
  - 卸载脚本结尾输出自检结果（mount / iptables / 进程 / 目录）
  - **结论：卸载后重启一次，即与安装前完全一致**

## 调试方法

1. 编译 DEBUG_TRACE=4 的 dropbear：
   ```sh
   sed -i 's/#define DEBUG_TRACE 0/#define DEBUG_TRACE 4/' src/default_options.h
   make clean && make -j4 STATIC=1 PROGRAMS=dropbear
   ```
   运行时加 -v -v -v -v，输出重定向到文件
2. TRACE4 会输出 checkusername 每一步（getpwnam、getusershell 逐条比对）、
   checkpubkeyperms 走过的每一级目录、authorized_keys 逐行解析
3. DEBUG_TRACE=0 的 release 版，失败原因不写入任何日志；
   dropbear_log 的默认实现不看日志级别，所有消息直接进 stderr，
   因此"日志中无 Child connection"可以确认连接未到达该进程
4. getusershell 名单在进程内缓存，修改 /etc/shells 后需重启 dropbear

## dropbear 版本差异

| dropbear 版本 | authorized_keys 选项 | shell 白名单校验 |
|---|---|---|
| ≤ 2022.x | `-A <文件>` | 无 |
| ≥ 2025/2026 | `-D <目录>` | pw_shell 须在 getusershell() 列表中 |
