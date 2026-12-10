# F50 SSH 服务（v2.0）

- 端口：**2222**
- 用户：`root`
- 密码：**`/data/adb/f50ssh/password.conf`**（明文，可直接查看/修改）
- 修改密码/端口后：`sh /data/adb/modules/f50_ssh/service.sh restart`
- 服务控制：`service.sh start|stop|restart|status`
- 注意：Magisk 里"停用模块"需重启设备后彻底关闭；要立即停止用 `service.sh stop`
