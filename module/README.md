# f50_ssh

- 端口：**2222**
- 用户：`root`
- 密码：**`/data/adb/f50ssh/password.conf`**（明文，可直接查看/修改）
- 修改密码/端口后：`sh /data/adb/modules/f50_ssh/service.sh restart`
- 服务控制：`service.sh start|stop|restart|status`
- 传文件：`scp -O -P 2222 文件 root@192.168.0.1:/data/local/tmp/`（必须加 `-O`，无 SFTP）
- 注意：Magisk 里"停用模块"需重启设备后彻底关闭；要立即停止用 `service.sh stop`
- 卸载：用 Magisk 移除后重启一次即完全干净；不要手动删模块目录（已手删则执行 `sh /data/adb/f50ssh/cleanup.sh`）
