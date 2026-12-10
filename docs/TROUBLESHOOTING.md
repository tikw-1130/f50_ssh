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
