/* mkpasswd: 生成 SHA-512 crypt 哈希，用于 dropbear 密码认证
 * 用法: mkpasswd '密码'   或   echo '密码' | mkpasswd
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>

extern char *crypt(const char *, const char *);

static void rand_salt(char *s, int n)
{
	static const char cs[] =
		"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
	unsigned seed = (unsigned)time(NULL) ^ (unsigned)getpid();
	int i;
	for (i = 0; i < n; i++) {
		seed = seed * 1103515245u + 12345u;
		s[i] = cs[(seed >> 16) % 62];
	}
	s[n] = 0;
}

int main(int argc, char **argv)
{
	char pw[512] = {0}, salt[32], spec[64];
	char *r;

	if (argc > 1) {
		strncpy(pw, argv[1], sizeof(pw) - 1);
	} else {
		if (!fgets(pw, sizeof(pw), stdin))
			return 1;
		size_t l = strlen(pw);
		while (l && (pw[l - 1] == '\n' || pw[l - 1] == '\r'))
			pw[--l] = 0;
	}
	if (!pw[0]) {
		fprintf(stderr, "mkpasswd: empty password\n");
		return 1;
	}
	rand_salt(salt, 16);
	snprintf(spec, sizeof(spec), "$6$%s$", salt);
	r = crypt(pw, spec);
	if (!r) {
		perror("crypt");
		return 1;
	}
	printf("%s\n", r);
	return 0;
}
