# 踩坑实录：在中兴随身WiFi固件上跑 dropbear

> 本文档记录 F50/U30 等中兴随身WiFi固件（stripped Android）上部署 dropbear SSH 时
> 实际踩到的每一个坑：现象 → 定位证据 → 根因（源码级）→ 修复。
> 如果你也在这类设备上做同样的事，按这份清单走可以少绕几小时弯路。

## 背景：这类固件有多"空"

用 TRACE 调试版 dropbear 实测确认（方法见文末）：

- **`/etc/passwd` 是 0 字节空文件**，没有任何用户行 → `getpwnam("root")` 永远失败 →
  任何登录方式（密码/公钥/空密码）都被判 "Login attempt for nonexistent user"
- **`/etc/shells` 不存在** → `getusershell()` 回退到内置名单 `{/bin/sh, /bin/csh}`
- 正因为登录体系不可用，UFI-TOOLS 的 RootShell 才用 socat unix socket 实现

结论：在这类固件上必须**凭空构造 /etc/passwd**（home、shell 都要精心选择），并补出 /etc/shells。

---

## 坑 1：Magisk 安装环境的 $ARCH 是 arm64 不是 aarch64

- **现象**：安装报 `! 当前架构: arm64，本模块仅支持 aarch64`
- **原因**：customize.sh 里的 `$ARCH` 取值为 `arm/arm64/x86/x64`；`aarch64` 是内核 `uname -m` 的输出
- **修复**：`if [ "$ARCH" != "arm64" ] && [ "$ARCH" != "aarch64" ]; then abort; fi`

## 坑 2：customize.sh 里用 $MODDIR 导致 chmod 静默失败

- **现象**：安装"成功"，但运行时所有二进制 `Permission denied`；安装日志看不到任何错误
- **原因**：安装环境的变量是 `$MODPATH`，`$MODDIR` 为空 → `chmod "$MODDIR/bin/dropbear"` 变成
  对不存在的 `/bin/dropbear` 操作，错误被 `2>/dev/null` 吞掉；解包后的文件又没有执行位
- **修复**：
  ```sh
  MODP="${MODPATH:-$MODDIR}"
  chmod 755 "$MODP/bin/"*
  ```
  另在 service.sh 启动时自愈 `chmod 755 "$MODDIR/bin/"*`（防解包丢执行位）
- **教训**：安装脚本里所有 stderr 重定向都要谨慎，静默失败比失败更可怕

## 坑 3：固件 /etc/passwd 为空且无 root 行

- **现象**：getpwnam("root") 永远失败；`grep '^root:' /etc/passwd` 无输出
- **原因**：中兴固件出厂移除了 root 用户条目（passwd 甚至整个为空）
- **修复**：构造标准 root 行，通过 **Magisk magic mount**（模块 `system/etc/passwd`，
  重启生效）+ **bind mount**（运行时立即生效）双通道覆盖 `/etc/passwd`
- **注意**：只覆盖 root 行的密码域，home/shell 字段见坑 6/坑 7 的讲究

## 坑 4：setpass 重复运行"自我截空"

- **现象**：第二次设置密码后 `/etc/passwd` 视图变成 0 字节
- **原因**：overlay 已挂载时，`cp /etc/passwd "$DST"` 的 src 与 dst 是**同一 inode**
  （dst 经 bind mount 就是 src），cp 先 O_TRUNC 再读 → 自我清空
- **修复**：
  1. 先 `umount` 再复制
  2. 写入后校验必须含 `^root:` 行，失败即中止不落盘
  3. 构造分支用单条 `echo`（原始 passwd 为空时，`grep -v '^root:' 空文件` 退出码 1
     会连带误判整组失败——`{ A; B; } || return 1` 的坑），或给 `grep -v` 补 `|| true`

## 坑 5：dropbear 2026 的 authorized_keys 选项从 `-A <文件>` 改为 `-D <目录>`

- **现象**：公钥通道静默失效；启动参数里没有该选项
- **原因**：2026.95 的 svr-runopts 只有 `-D <dir>`，语义为读取 `<dir>/authorized_keys`
- **修复**：检测 usage 文本中的 `authorized_keys` 关键字后传 `-D`；旧版兼容 `-A`
  ```sh
  if "$DB" -h 2>&1 | grep -q 'authorized_keys'; then
    AOPT="-D $SSH_DIR"
  elif "$DB" -h 2>&1 | grep -q -- '-A '; then
    AOPT="-A $SSH_DIR/authorized_keys"
  fi
  ```

## 坑 6：公钥严格模式——home 权限链（checkpubkeyperms）

- **现象**：公钥被**静默**拒绝（失败原因只在 TRACE 里，release 版不打印，日志表面完全干净）
- **原因**：dropbear 从 authorized_keys 文件**逐级向上**检查目录权限（owner 必须是
  本人/root、不可组写/他人可写），直到 pw_dir 为止。若 root 行 home=`/`，
  检查会一路走到 `/data`——它是 `0771 system:system`（组可写）→ 拒绝
- **修复**：root 行 home 设为**模块目录本身**（`/data/adb/f50ssh`，700 root）——
  检查到 home 即停，走不到 /data
- **教训**：release 版 dropbear 所有失败原因只存在于 TRACE，日志表面完全静默；
  不要被"日志干净"迷惑，用 DEBUG_TRACE=4 的调试版定位（见文末）

## 坑 7：getusershell() 白名单与进程内缓存

- **现象**：`checkusername` 打印 `no matching shell`（TRACE）→ **所有认证方式被拒，包括密码**
- **原因**：dropbear 校验 pw_shell 必须在 `getusershell()` 列表中；该列表读 `/etc/shells`，
  **文件不存在则回退内置名单 `{/bin/sh, /bin/csh}`**。中兴固件：无 /etc/shells，且
  pw_shell=/system/bin/sh 不在回退名单里。另外——**名单在每个 dropbear 进程首次调用时
  缓存**，修改 /etc/shells 后必须重启 dropbear 进程才生效
- **修复**：
  1. 让 `/etc/shells` 出现（magic mount 新文件/bind mount 已有文件），内容含
     `/system/bin/sh` 与 `/bin/sh` 两条
  2. passwd 的 shell 字段直接用内置名单内的 `/bin/sh`（/bin 是 /system/bin 的软链）
  3. **重启 dropbear 进程**（kill + 重新拉起）

## 坑 8：换密码后不生效——挂载源切换

- **现象**：重启后按老办法改 `/data/adb/f50ssh/passwd`，视图不变
- **原因**：重启后 `/etc/passwd` 的挂载源变为 Magisk magic mount 的**模块内文件**
  `system/etc/passwd`；模块更新时该文件会被 modules_update 替换掉，旧副本丢失
- **修复**：setpass **双写**两个文件（挂载源 + 模块副本），并写透当前生效的那个
- **教训**：同一文件可能有多个潜在挂载源，所有副本都保持同步才是持久的

---

## 调试方法论（强烈推荐）

1. **编译 DEBUG_TRACE=4 的调试版 dropbear**：
   ```sh
   sed -i 's/#define DEBUG_TRACE 0/#define DEBUG_TRACE 4/' src/default_options.h
   make clean && make -j4 STATIC=1 PROGRAMS=dropbear
   ```
   运行时加 `-v -v -v -v`，输出重定向到文件
2. **TRACE4 会逐行打印**：checkusername 的每一步（getpwnam、getusershell 逐条比对）、
   checkpubkeyperms 走过的每一级目录、authorized_keys 逐行解析——本仓库记录的全部坑
   都是靠它定位的
3. **注意**：DEBUG_TRACE=0 的 release 版，`TRACE()` 宏整体编译为空，失败原因零输出；
   `generic_dropbear_log` 不看日志级别、所有 dropbear_log 都进 stderr——所以
   "日志里没有 Child connection" 可以直接断言连接没到达该进程，这是很有效的排除法
4. **getusershell 的白名单在每个进程内缓存**：改 /etc/shells 后，跑一次
   `kill $(pidof dropbear)` 重启服务，否则看到的还是旧名单

## 版本适配速查

| dropbear 版本 | authorized_keys 选项 | shell 白名单校验 |
|---|---|---|
| ≤ 2022.x | `-A <文件>` | 无此校验（pw_shell 任意） |
| ≥ 2025/2026 | `-D <目录>`（读 `<目录>/authorized_keys`） | 必须在 getusershell() 列表中 |

> 精确边界以所用版本的 `svr-runopts.c` / `svr-auth.c` 源码为准。
