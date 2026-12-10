# F50SSH · 随身WiFi SSH 服务模块

为中兴 **F50 / U30 Air** 等 **aarch64 随身WiFi** 打造的极简 Magisk SSH 模块（dropbear 2026.95 静态编译）。装好即用，无需重启。

- **默认即用**：安装完成默认密码 `admin`，端口 `2222`
- **密码可视化**：明文存于 `/data/adb/f50ssh/password.conf`，进设备可直接查看/修改
- **一键改密码**：`sh /data/adb/modules/f50_ssh/bin/setpass.sh '新密码'`
- **服务控制**：`service.sh start|stop|restart|status`
- **固件深度适配**：空 `/etc/passwd` / shells 白名单 / dropbear 严格模式 / `-D` 新选项（详见 [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)）
- **极简**：不含 ttyd 与公钥体系（本机 UFI-TOOLS 自带网页终端 1146 端口）；常驻内存 ≈ 0.4 MB

## 📦 安装（3 步）

1. Magisk 安装 [Releases](../../releases) 中的 `F50SSH_*.zip`
2. 设备内执行（修改密码，可选）：
   ```sh
   sh /data/adb/modules/f50_ssh/bin/setpass.sh '你的密码'
   ```
3. SSH 客户端连接：`root@<设备IP>:2222`

> 默认管理地址 `192.168.0.1`。Magisk 里"停用模块"+重启 = 彻底关闭服务；要立即停止执行 `service.sh stop`。

## ⚙️ 配置文件

**`/data/adb/f50ssh/password.conf`**（SSH 密码，明文，可直接查看/修改）：
```sh
# SSH 登录密码（明文保存，可直接修改本行）
# 修改后执行: sh /data/adb/modules/f50_ssh/service.sh restart
PASSWORD='admin'
```

**`/data/adb/f50ssh/ssh.opts`**（可选，不存在则用默认值）：
```sh
SSH_ENABLE=1      # 0=关闭 SSH
SSH_PORT=2222     # SSH 端口
```

## 🔍 排错

```sh
sh /data/adb/modules/f50_ssh/service.sh status
tail -30 /data/adb/f50ssh/sshd.log
grep '^root:' /etc/passwd      # 应含 root:$6$...:/bin/sh
```

更多现象→原因→修法见 [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

## 🔨 构建

```sh
scripts/build-dropbear.sh   # 交叉编译静态 aarch64 dropbear 全家桶 + mkpasswd
```

依赖：`curl`、`tar`、`xz`、`make`，无需 root。产物直接更新到 `module/bin/`。

## 📄 许可

- 本模块：[MIT](LICENSE)
- 第三方组件（dropbear / libtomcrypt / libtommath）：宽松许可，署名见 [NOTICE.md](NOTICE.md)

## 🙏 致谢

- [kanoqwq/UFI-TOOLS](https://github.com/kanoqwq/UFI-TOOLS) —— 随身WiFi 玩法生态核心项目
- [mkj/dropbear](https://github.com/mkj/dropbear) —— SSH 上游
- [bootlin.com](https://toolchains.bootlin.com) —— aarch64 musl 交叉工具链
