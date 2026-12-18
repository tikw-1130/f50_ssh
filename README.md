# f50_ssh

中兴 F50 / U30 Air 等 aarch64 随身WiFi 的 Magisk SSH 服务模块。

## 模块调用的服务

| 文件 | 说明 |
|---|---|
| bin/dropbear | SSH 服务端，dropbear 2026.95，静态编译，默认端口 2222 |
| bin/dropbearkey | SSH 主机密钥生成工具 |
| bin/dbclient | SSH 客户端 |
| bin/scp | 文件传输 |
| bin/mkpasswd | SHA-512 密码哈希工具 |
| bin/setpass.sh | 密码设置脚本 |
| /data/adb/f50ssh/passwd | /etc/passwd 覆盖（magic mount / bind mount） |
| /data/adb/f50ssh/shells | /etc/shells 覆盖 |

第三方组件许可见 NOTICE.md。

## 使用方法

安装模块后的默认配置：端口 2222，用户 root，密码 admin。

密码查看与修改：

- 密码保存在 `/data/adb/f50ssh/password.conf`，明文格式，设备内可直接查看和编辑
- 一键修改：`sh /data/adb/modules/f50_ssh/bin/setpass.sh '新密码'`
- 手动修改该文件后执行：`sh /data/adb/modules/f50_ssh/service.sh restart`

服务控制：

```sh
sh /data/adb/modules/f50_ssh/service.sh start    # 启动
sh /data/adb/modules/f50_ssh/service.sh stop     # 停止
sh /data/adb/modules/f50_ssh/service.sh restart  # 重启
sh /data/adb/modules/f50_ssh/service.sh status   # 查看状态与密码配置
```

客户端连接：`root@192.168.0.1:2222`

文件传输（scp）：

```sh
scp -O -P 2222 本地文件 root@192.168.0.1:/data/local/tmp/    # 上传
scp -O -P 2222 root@192.168.0.1:/data/local/tmp/文件 ./      # 下载
```

- **必须加 `-O`**：dropbear 不带 sftp-server，OpenSSH 9+ 的 `scp` 默认走 SFTP 协议；本模块已关闭 SFTP 子系统
- v1.0.1 起 `scp` / `dbclient` 已进入会话 PATH（`/data/adb/f50ssh/bin`），无需写全路径

可选配置 `/data/adb/f50ssh/ssh.opts`：

```sh
SSH_ENABLE=0      # 关闭 SSH 服务
SSH_PORT=2222     # SSH 端口
```

日志：`/data/adb/f50ssh/sshd.log`

Magisk 中停用模块并重启设备即彻底关闭服务；需立即停止执行 `service.sh stop`。

## 卸载

- **用 Magisk 卸载**（App 内移除 / `magisk --remove-modules`），卸载脚本会清掉进程、
  bind mount、iptables 专用链 `F50SSH` 和 `/data/adb/f50ssh` 整个目录
- 卸载后**重启一次**即完全干净：Magisk boot 期的 magic mount
  （`/system/etc/passwd`、`/system/etc/shells` 覆盖）与注入内核运行态的
  SELinux 规则（`magiskpolicy --live`）只能在重启时清除
- **不要手动 `rm -rf /data/adb/modules/f50_ssh`**：那样 uninstall.sh 不会执行。
  如果已经手删了，执行兜底脚本：`sh /data/adb/f50ssh/cleanup.sh`（它会清进程、
  挂载、iptables 链并删除 `/data/adb/f50ssh`），然后重启

## 特性

- dropbear 2026.95 静态编译（aarch64/musl），无动态库依赖，常驻内存约 0.4 MB
- 密码明文配置文件，设备内可直接查看和修改
- SHA-512 密码哈希
- 开机自启；Magisk 停用模块并重启设备即关闭
- 端口占用检测：端口被占用时自动跳过启动
- 中兴固件适配：空 /etc/passwd、无 root 用户行、/etc/shells 白名单、dropbear 严格模式 home 检查、getusershell 进程内缓存
- 会话 PATH 追加 `/data/adb/f50ssh/bin`（编译期 `DEFAULT_ROOT_PATH`），`scp` / `dbclient` 可直接调用
