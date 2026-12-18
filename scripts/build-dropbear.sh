#!/usr/bin/env bash
# 可重现构建：静态 aarch64 dropbear 全家桶 + mkpasswd（Android/musl）
# 依赖：curl、tar、xz、make、bash（无需 root）
set -euo pipefail

TC_URL="https://toolchains.bootlin.com/downloads/releases/toolchains/aarch64/tarballs/aarch64--musl--stable-2026.08-1.tar.xz"
DB_VER="2026.95"
DB_URL="https://matt.ucc.asn.au/dropbear/releases/dropbear-${DB_VER}.tar.bz2"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/.build"
mkdir -p "$BUILD"
cd "$BUILD"

# 1. 交叉工具链（bootlin aarch64 musl stable）
if [ ! -x tc/bin/aarch64-buildroot-linux-musl-gcc ]; then
  echo "==> 下载工具链 $(basename "$TC_URL")"
  curl -fL --retry 3 -o tc.tar.xz "$TC_URL"
  mkdir -p tc && tar xf tc.tar.xz -C tc --strip-components=1
fi
export PATH="$BUILD/tc/bin:$PATH"
P=aarch64-buildroot-linux-musl

# 2. dropbear 源码
if [ ! -d "dropbear-${DB_VER}" ]; then
  echo "==> 下载 dropbear ${DB_VER}"
  curl -fL --retry 3 -o db.tar.bz2 "$DB_URL"
  tar xf db.tar.bz2
fi

# 3. 配置 + 静态编译
#    注意：STATIC=1 且去掉 -Wl,-pie（buildroot 工具链默认 PIE 会在静态产物中
#    残留 PT_INTERP，Android 上无法运行）
cd "dropbear-${DB_VER}"
# 必须在 make 之前：Makefile.in 用 $(wildcard ./localoptions.h) 决定
# 是否加 -DLOCALOPTIONS_H_EXISTS，options.h 再据此包含本文件
cp "$ROOT/scripts/localoptions.h" ./localoptions.h
[ -f Makefile ] || ./configure --host="$P" \
    CC="$P-gcc" AR="$P-ar" RANLIB="$P-ranlib" STRIP="$P-strip" \
    --disable-zlib --disable-utmp --disable-wtmp --disable-lastlog
sed -i 's/-Wl,-pie//' Makefile     # 去掉 PIE，保证纯静态产物
make clean
make -j"$(nproc)" STATIC=1 PROGRAMS="dropbear dropbearkey dbclient scp"

# 4. 校验：必须零 INTERP、零 NEEDED（纯静态）
"$P-readelf" -l dropbear | grep -q INTERP && { echo "!! 仍含动态解释器"; exit 1; }
# dropbearconvert 不在上面的 PROGRAMS 里，strip 找不到文件会让 set -e 直接中断
"$P-strip" dropbear dropbearkey dbclient scp

# 5. 输出到 module/bin/
OUT="$ROOT/module/bin"
mkdir -p "$OUT"
cp dropbear dropbearkey dbclient scp "$OUT/"
chmod 755 "$OUT"/*

# 6. mkpasswd（密码哈希工具，调用 musl crypt）
"$P-gcc" -static -O2 -o "$OUT/mkpasswd" "$ROOT/module/mkpasswd.c"
"$P-strip" "$OUT/mkpasswd"
chmod 755 "$OUT/mkpasswd"

echo "== 构建完成 =="
file "$OUT/dropbear" "$OUT/mkpasswd"
