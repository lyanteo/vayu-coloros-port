// rdswap: ganti ramdisk boot.img (header v0/v1/v2) langsung di partisi, kernel/dtb/dtbo yang terpasang TETAP.
// Dipakai zip TWRP port One UI vayu: kernel pengguna (mis. E404 4.19) dipertahankan, ramdisk diganti milik port
// (fstab first-stage One UI + perekam log), cmdline ditambah parameter yang belum ada.
// Pakai: rdswap <blok_boot> <ramdisk.gz> <backup_boot_asli.img> "<param1 param2 ...>"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/ioctl.h>
#include <linux/fs.h>

static uint32_t rd32(const unsigned char *p) { uint32_t v; memcpy(&v, p, 4); return v; }
static void wr32(unsigned char *p, uint32_t v) { memcpy(p, &v, 4); }
static size_t al(size_t n, size_t pg) { return (n + pg - 1) / pg * pg; }
static unsigned char *slurp(const char *p, size_t *n) {
  int fd = open(p, O_RDONLY); if (fd < 0) { perror(p); return NULL; }
  struct stat st; off_t sz = 0;
  if (fstat(fd, &st) == 0 && S_ISBLK(st.st_mode)) { uint64_t b = 0; ioctl(fd, BLKGETSIZE64, &b); sz = (off_t)b; }
  else sz = lseek(fd, 0, SEEK_END);
  lseek(fd, 0, SEEK_SET);
  unsigned char *d = malloc(sz ? sz : 1); size_t got = 0;
  while (got < (size_t)sz) { ssize_t r = read(fd, d + got, sz - got); if (r <= 0) break; got += r; }
  close(fd); *n = got; return d;
}

int main(int c, char **v) {
  if (c < 5) { fprintf(stderr, "pakai: rdswap blok ramdisk.gz backup.img params\n"); return 2; }
  size_t bn, rn; unsigned char *b = slurp(v[1], &bn), *rd = slurp(v[2], &rn);
  if (!b || !rd || bn < 4096) { fprintf(stderr, "gagal membaca\n"); return 1; }
  if (memcmp(b, "ANDROID!", 8)) { fprintf(stderr, "bukan boot.img Android\n"); return 1; }
  if (rn < 18 || rd[0] != 0x1f || rd[1] != 0x8b) { fprintf(stderr, "ramdisk bukan gzip\n"); return 1; }
  uint32_t ks = rd32(b + 8), rs = rd32(b + 16), ss = rd32(b + 24), pg = rd32(b + 36), ver = rd32(b + 40);
  if (ver > 2 || pg < 2048 || pg > 16384) { fprintf(stderr, "header v%u / page %u tidak didukung\n", ver, pg); return 1; }
  uint32_t rds = ver >= 1 ? rd32(b + 1632) : 0, dts = ver >= 2 ? rd32(b + 1648) : 0;
  size_t ko = pg, ro = ko + al(ks, pg), so = ro + al(rs, pg), rdo = so + al(ss, pg), dto = rdo + al(rds, pg);
  size_t end = dto + al(dts, pg);
  if (end > bn) { fprintf(stderr, "boot terpasang rusak/terpotong (%zu > %zu)\n", end, bn); return 1; }
  // simpan boot asli (dipotong sampai akhir isi)
  FILE *bk = fopen(v[3], "wb"); if (!bk || fwrite(b, 1, end, bk) != end) { perror("backup"); return 1; } fclose(bk);
  // header baru: ukuran ramdisk + cmdline
  unsigned char h[4096]; memset(h, 0, sizeof h); memcpy(h, b, pg < 4096 ? pg : 4096);
  wr32(h + 16, (uint32_t)rn);
  char *m = (char *)h + 64, *x = (char *)h + 608; size_t ml = strnlen(m, 512), xl = strnlen(x, 1024);
  char add[1024]; strncpy(add, v[4], sizeof add - 1); add[sizeof add - 1] = 0;
  for (char *t = strtok(add, " "); t; t = strtok(NULL, " ")) {
    char all[1600]; snprintf(all, sizeof all, " %.*s %.*s ", (int)ml, m, (int)xl, x);
    char pat[300]; snprintf(pat, sizeof pat, " %s ", t);
    if (strstr(all, pat)) { printf("cmdline sudah ada: %s\n", t); continue; }
    size_t tl = strlen(t);
    if (ml + 1 + tl < 512) { m[ml] = ' '; memcpy(m + ml + 1, t, tl); ml += 1 + tl; m[ml] = 0; }
    else if (xl + 1 + tl < 1024) { x[xl] = ' '; memcpy(x + xl + 1, t, tl); xl += 1 + tl; x[xl] = 0; }
    else { fprintf(stderr, "cmdline penuh: %s\n", t); return 1; }
    printf("cmdline ditambah: %s\n", t);
  }
  size_t nend = pg + al(ks, pg) + al(rn, pg) + al(ss, pg) + al(rds, pg) + al(dts, pg);
  if (nend > bn) { fprintf(stderr, "boot baru (%zu) lebih besar dari partisi (%zu)\n", nend, bn); return 1; }
  unsigned char *n = calloc(1, nend); size_t o = 0;
  memcpy(n, h, pg < 4096 ? pg : 4096); o = pg;
  memcpy(n + o, b + ko, ks); o += al(ks, pg);
  memcpy(n + o, rd, rn); o += al(rn, pg);
  memcpy(n + o, b + so, ss); o += al(ss, pg);
  memcpy(n + o, b + rdo, rds); o += al(rds, pg);
  memcpy(n + o, b + dto, dts); o += al(dts, pg);
  if (ver >= 1 && rds) { uint64_t off = pg + al(ks, pg) + al(rn, pg) + al(ss, pg); memcpy(n + 1636, &off, 8); }
  int fd = open(v[1], O_WRONLY | O_SYNC); if (fd < 0) { perror("buka tulis"); return 1; }
  if (pwrite(fd, n, nend, 0) != (ssize_t)nend) { perror("tulis"); return 1; }
  fsync(fd); close(fd);
  printf("boot: kernel %u B + ramdisk port %zu B (lama %u B), dtb %u B, header v%u\n", ks, rn, rs, dts, ver);
  printf("cmdline: %.*s\n", (int)ml, m);
  return 0;
}
