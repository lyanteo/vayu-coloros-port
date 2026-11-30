// Pembungkus /system/bin/bpfloader (port One UI vayu, patch 6.6).
// 1) Jalankan bpfloader asli (bpfloader.real) dengan log diarahkan ke /dev/kmsg (ANDROID_FILE__dev_kmsg),
//    supaya alasan gagalnya terlihat di log boot.
// 2) Kalau gagal: catat status, set bpf.progs_loaded=1 (yang ditunggu netd), lalu keluar 0 supaya
//    'reboot_on_failure reboot,bpfloader-failed' tidak memicu reboot. BPF platform (statistik CPU/GPU)
//    mungkin tidak aktif, jaringan (NetBpfLoad) sudah dimuat sebelumnya.
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
static int k = -1;
static void klog(const char *m) { if (k >= 0) { dprintf(k, "<3>vayu-bpfwrap: %s\n", m); } }
static int run(char *const av[]) {
  pid_t p = fork();
  if (p == 0) { execv(av[0], av); _exit(127); }
  if (p < 0) return -1;
  int st = 0; while (waitpid(p, &st, 0) < 0) {}
  return st;
}
int main(int c, char **v) {
  k = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);
  if (!getenv("ANDROID_FILE__dev_kmsg")) {
    int kd = open("/dev/kmsg", O_WRONLY);  // diwarisi bpfloader.real
    if (kd >= 0) { char b[16]; snprintf(b, sizeof b, "%d", kd); setenv("ANDROID_FILE__dev_kmsg", b, 1); }
  }
  char *av[64]; int n = 0; av[n++] = "/system/bin/bpfloader.real";
  for (int i = 1; i < c && n < 62; i++) av[n++] = v[i];
  av[n] = NULL;
  klog("menjalankan /system/bin/bpfloader.real");
  int st = run(av);
  char m[160];
  if (WIFEXITED(st)) snprintf(m, sizeof m, "bpfloader.real exit=%d", WEXITSTATUS(st));
  else if (WIFSIGNALED(st)) snprintf(m, sizeof m, "bpfloader.real terbunuh sinyal=%d", WTERMSIG(st));
  else snprintf(m, sizeof m, "bpfloader.real status=0x%x", st);
  klog(m);
  if (!(WIFEXITED(st) && WEXITSTATUS(st) == 0)) {
    char *sp[] = { "/system/bin/setprop", "bpf.progs_loaded", "1", NULL };
    int s2 = run(sp);
    snprintf(m, sizeof m, "gagal diabaikan: setprop bpf.progs_loaded=1 (status %d), lanjut boot", s2);
    klog(m);
  }
  return 0;
}
