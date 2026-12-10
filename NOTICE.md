# 第三方组件与许可（NOTICE）

本仓库（module/ 目录及其产物）包含以下第三方组件，均为宽松许可，在此致谢并声明：

## 1. dropbear 2026.95（SSH 服务端/客户端）

- 上游：https://github.com/mkj/dropbear
- 许可：MIT（Copyright (c) 2002-2020 Matt Johnston；部分客户端代码 (c) 2004 Mihnea Stoenescu）
- 内置 libtomcrypt / libtommath，随源码附带其各自的宽松许可
- `module/bin/{dropbear,dropbearkey,dbclient,scp}` 为本项目使用
  bootlin aarch64 musl 工具链从上游源码静态编译的产物（构建脚本见 `scripts/build-dropbear.sh`）

> 原文节选：
> Copyright (c) 2002-2020 Matt Johnston
> Portions copyright (c) 2004 Mihnea Stoenescu
> All rights reserved.
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.

## 2. mkpasswd（密码哈希工具）

- `module/mkpasswd.c` / `module/bin/mkpasswd` 为本项目原创（MIT），调用 musl libc 的
  crypt() 生成 SHA-512 哈希

## 3. 构建工具链

- [bootlin.com](https://toolchains.bootlin.com) aarch64 musl 稳定版交叉工具链（仅构建期使用，不随产物分发）

## 4. 致谢

- [kanoqwq/UFI-TOOLS](https://github.com/kanoqwq/UFI-TOOLS) —— 随身WiFi 玩法生态的核心项目，
  本模块的适配思路（固件 passwd/shells 特性）源于在该生态上的实践
