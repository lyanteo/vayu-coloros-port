// Pencatat log pra-init patch 3 (One UI vayu). Jalan sebagai /init (PID 1).
// Anak proses membaca /dev/kmsg terus-menerus dan menulis langsung (O_SYNC) ke
// partisi cache mulai offset 32 MiB, lalu PID 1 exec /init.real.
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <dirent.h>
#include <errno.h>
#include <time.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <poll.h>
#include <sys/sysmacros.h>

#define OFF (32LL<<20)
#define MAXB (11<<20)
#define BLK 4096
static char buf[MAXB+BLK*2];
static long len=0, flushed=0;
static int fd=-1;

static void ap(const char*s,long n){ if(len+n>MAXB) n=MAXB-len; if(n>0){memcpy(buf+len,s,n);len+=n;} }
static void aps(const char*s){ap(s,strlen(s));}
static const char*END="\n=== VAYU-RAWLOG-END ===\n";
static void flush(void){
  long start=(flushed/BLK)*BLK; long e=len; long el=strlen(END);
  memcpy(buf+len,END,el); long tot=e+el; long wend=((tot+BLK-1)/BLK)*BLK;
  memset(buf+tot,0,wend-tot);
  if(pwrite(fd,buf+start,wend-start,OFF+start)<0){}
  flushed=len;
}
static double up(void){struct timespec t;clock_gettime(CLOCK_BOOTTIME,&t);return t.tv_sec+t.tv_nsec/1e9;}

static int findcache(char*out){
  DIR*d=opendir("/vt/sys/class/block"); if(!d) return -1; struct dirent*e; char p[512],l[256];
  while((e=readdir(d))){ if(e->d_name[0]=='.')continue;
    snprintf(p,sizeof p,"/vt/sys/class/block/%s/uevent",e->d_name);
    FILE*f=fopen(p,"r"); if(!f)continue; int maj=-1,min=-1,hit=0;
    while(fgets(l,sizeof l,f)){ if(!strcmp(l,"PARTNAME=cache\n"))hit=1; sscanf(l,"MAJOR=%d",&maj); sscanf(l,"MINOR=%d",&min);}
    fclose(f);
    if(hit&&maj>=0){ mknod("/vt/cache",S_IFBLK|0600,makedev(maj,min)); strcpy(out,"/vt/cache"); closedir(d); return 0; }
  }
  closedir(d); return -1;
}

static void child(int k){
  char h[256]; snprintf(h,sizeof h,"=== VAYU-RAWLOG uptime=%.2f tahap=PRA-INIT(patch3, pembaca kmsg langsung) ===\n",up());
  aps(h); if(k<0) aps("[patch3] /dev/kmsg tidak bisa dibuka\n"); flush();
  double t0=up(), last=0; char r[8192];
  while(up()-t0<240){
    if(k>=0){ struct pollfd p={k,POLLIN,0}; poll(&p,1,200);
      int got=0; for(;;){ ssize_t n=read(k,r,sizeof r-1); if(n<0){ if(errno==EPIPE)continue; break;} if(n==0)break;
        r[n]=0; char*s=strchr(r,';'); unsigned long long ts=0; sscanf(r,"%*[^,],%*[^,],%llu",&ts);
        char line[64]; snprintf(line,sizeof line,"[%5llu.%06llu] ",ts/1000000,ts%1000000);
        aps(line); if(s){char*nl=strchr(s+1,'\n'); ap(s+1,nl?nl-s:strlen(s+1));} else ap(r,n);
        got=1; }
      if(got) flush();
    } else usleep(200000);
    if(up()-last>5){ char m[96]; snprintf(m,sizeof m,"[patch3] masih hidup uptime=%.1f\n",up()); aps(m); flush(); last=up(); }
    if(len>=MAXB) break;
  }
  aps("[patch3] selesai merekam (batas waktu/ukuran)\n"); flush(); _exit(0);
}

int main(int argc,char**argv){
  int k=-1;
  mkdir("/vt",0700);
  if(mount("tmpfs","/vt","tmpfs",0,"size=1m")==0){
    mkdir("/vt/sys",0700); mkdir("/vt/dev",0700);
    int ms=mount("sysfs","/vt/sys","sysfs",0,0)==0;
    int md=mount("devtmpfs","/vt/dev","devtmpfs",0,0)==0;
    char dev[64];
    if(ms) for(int i=0;i<30;i++){ if(findcache(dev)==0)break; usleep(100000); }
    fd=open("/vt/cache",O_WRONLY|O_SYNC);
    k=open("/vt/dev/kmsg",O_RDONLY|O_NONBLOCK);
    if(k<0){ mknod("/vt/kmsg",S_IFCHR|0600,makedev(1,11)); k=open("/vt/kmsg",O_RDONLY|O_NONBLOCK); }
    // WAJIB dilepas sebelum init asli jalan: SwitchRoot memindahkan semua mount dan akan FATAL
    if(md) umount2("/vt/dev",MNT_DETACH);
    if(ms) umount2("/vt/sys",MNT_DETACH);
    umount2("/vt",MNT_DETACH);
  }
  rmdir("/vt");
  if(fd>=0){ pid_t p=fork(); if(p==0){ setsid(); child(k); } }
  if(fd>=0) close(fd);
  if(k>=0) close(k);
  argv[0]="/init";
  execv("/init.real",argv);
  execv("/init.real",argv); return 1;
}
