#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static int arg(const char *text, uint64_t cap, uint64_t *ret) {
    char *end = NULL;
    if (!text[0] || strspn(text, "0123456789") != strlen(text)) return 0;
    errno = 0;
    unsigned long long value = strtoull(text, &end, 10);
    if (errno || *end || !value || value > cap) return 0;
    *ret = (uint64_t)value;
    return 1;
}
static uint64_t rng(uint64_t *s) {
    uint64_t x=*s;
    x^=x<<13; x^=x>>7; x^=x<<17;
    return *s=x;
}
/* Inspect its conditional branch in the compiled binary before comparing KPIs. */
__attribute__((noinline)) static uint64_t branches(
        const volatile unsigned char *a, size_t n, uint64_t rounds) {
    uint64_t s=0;
    for(uint64_t r=0;r<rounds;r++)
        for(size_t i=0;i<n;i++) {
            if(a[i]) s += i+7u;
            else s += i+3u;
        }
    return s;
}
__attribute__((noinline)) static uint32_t chase(
        const uint32_t *a, size_t stride, uint32_t j, uint64_t steps) {
    for(uint64_t i=0;i<steps;i++) j=a[(size_t)j*stride];
    return j;
}
static int stamp(uint64_t *out) {
    struct timespec t;
    if(clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
    *out=(uint64_t)t.tv_sec*UINT64_C(1000000000)+(uint64_t)t.tv_nsec;
    return 1;
}
int main(int argc, char **argv) {
    uint64_t kib, count, seed, t0, t1, result, steps;
    if(argc!=5 || !arg(argv[2],65536,&kib) || !arg(argv[3],50000000,&count) ||
            !arg(argv[4],UINT64_MAX,&seed)) goto usage;
    const char *m=argv[1];
    size_t bytes=(size_t)kib*1024u, stride=1, n=0, element=sizeof(uint32_t);
    uint64_t expected;
    if(!strcmp(m,"branch-block") || !strcmp(m,"branch-shuffle")) {
        n=bytes; element=1;
        if(count>50000000/n) goto usage;
        steps=count*n;
        unsigned char *a=malloc(n);
        if(!a) return 1;
        memset(a,0,n/2);memset(a+n/2,1,n-n/2);
        if(!strcmp(m,"branch-shuffle"))
            for(size_t i=n-1;i>0;i--) {
                size_t j=(size_t)(rng(&seed)%(i+1));
                unsigned char t=a[i];a[i]=a[j];a[j]=t;
            }
        expected=count*(((uint64_t)n*(n-1))/2+5*(uint64_t)n);
        if(!stamp(&t0)){free(a);return 1;}
        result=branches(a,n,count);
        if(!stamp(&t1)){free(a);return 1;}
        free(a);
    } else {
        const int page=!strcmp(m,"page-cycle")||!strcmp(m,"page-shuffle");
        const int shuffle=!strcmp(m,"page-shuffle")||!strcmp(m,"chase-shuffle");
        if(!page && !shuffle && strcmp(m,"chase-cycle")) goto usage;
        long sys_page=sysconf(_SC_PAGESIZE);
        if(page&&(sys_page<4096||sys_page>65536)) return 1;
        stride=page?(size_t)sys_page/sizeof(uint32_t):1;
        n=bytes/(stride*sizeof(uint32_t));if(n<2)goto usage;
        /* Bound auxiliary space independently; 64MiB data plus at most 64MiB indices. */
        uint32_t *a=calloc(n*stride,sizeof(uint32_t)),*idx=malloc(n*sizeof(uint32_t));
        if(!a||!idx){free(a);free(idx);return 1;}
        for(size_t i=0;i<n;i++)idx[i]=(uint32_t)i;
        if(shuffle)
            for(size_t i=n-1;i>1;i--) {
                size_t j=1+(size_t)(rng(&seed)%i);
                uint32_t x=idx[i];idx[i]=idx[j];idx[j]=x;
            }
        for(size_t i=0;i<n;i++)a[(size_t)idx[i]*stride]=idx[(i+1)%n];
        expected=idx[count%n];free(idx);steps=count;
        if(!stamp(&t0)){free(a);return 1;}
        result=chase(a,stride,0,count);
        if(!stamp(&t1)){free(a);return 1;}
        free(a);
    }
    if(result!=expected || t1<t0) return 3;
    printf("{\"mode\":\"%s\",\"bytes\":%zu,\"entries\":%zu,\"stride_bytes\":%zu,"
           "\"steps\":%" PRIu64 ",\"checksum\":%" PRIu64 ",\"elapsed_ns\":%" PRIu64 "}\n",
           m,n*stride*element,n,stride*element,steps,result,t1-t0);
    return 0;
usage:
    fputs("Uso: micro MODO KiB TRABAJO SEMILLA (todos acotados, positivos).\n",stderr);
    return 2;
}
