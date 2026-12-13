#define _GNU_SOURCE
#include <errno.h>
#include <inttypes.h>
#include <pthread.h>
#include <sched.h>
#include <stdalign.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { LINE = 64 };
struct shared {
    alignas(LINE) _Atomic uint64_t counter[2];
    alignas(LINE) _Atomic uint64_t padded[2][LINE/sizeof(_Atomic uint64_t)];
    alignas(LINE) _Atomic uint64_t token;
    alignas(LINE) atomic_bool start, stop;
    atomic_uint ready;
    uint64_t deadline, rounds;
    int mode;
};
struct job { struct shared *s; unsigned i, cpu; uint64_t elapsed; };

static uint64_t now_ns(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
    return (uint64_t)t.tv_sec*UINT64_C(1000000000)+(uint64_t)t.tv_nsec;
}
static void relax(void) {
#if defined(__i386__) || defined(__x86_64__)
    __asm__ volatile ("pause" ::: "memory");
#else
    atomic_signal_fence(memory_order_seq_cst);
#endif
}
static bool aborting(struct shared *s) {
    uint64_t now=now_ns();
    if (atomic_load_explicit(&s->stop,memory_order_acquire)) return true;
    if (!now || now>=s->deadline) {
        atomic_store_explicit(&s->stop,true,memory_order_release);
        return true;
    }
    return false;
}
static void *worker(void *data) {
    struct job *j=data;
    struct shared *s=j->s;
    cpu_set_t set;
    CPU_ZERO(&set); CPU_SET(j->cpu,&set);
    if (pthread_setaffinity_np(pthread_self(),sizeof(set),&set)) {
        atomic_store_explicit(&s->stop,true,memory_order_release);
        return NULL;
    }
    atomic_fetch_add_explicit(&s->ready,1,memory_order_release);
    while (!atomic_load_explicit(&s->start,memory_order_acquire)) {
        if (aborting(s)) return NULL;
        sched_yield();
    }
    uint64_t begin=now_ns();
    if (s->mode==0) {
        for (uint64_t r=0;r<s->rounds;r++) {
            uint64_t expected=2*r+j->i;
            unsigned spin=0;
            while (atomic_load_explicit(&s->token,memory_order_acquire)!=expected) {
                if ((spin++ & 2047u)==0 && aborting(s)) return NULL;
                relax();
            }
            atomic_store_explicit(&s->token,expected+1,memory_order_release);
            if ((r&2047u)==0 && aborting(s)) return NULL;
        }
    } else {
        _Atomic uint64_t *a=s->mode==1? &s->counter[j->i] : &s->padded[j->i][0];
        for(uint64_t r=0;r<s->rounds;r++) {
            atomic_fetch_add_explicit(a,1,memory_order_relaxed);
            if ((r&2047u)==0 && aborting(s)) return NULL;
        }
    }
    uint64_t end=now_ns();
    if (!begin || end<begin) atomic_store_explicit(&s->stop,true,memory_order_release);
    else j->elapsed=end-begin;
    return NULL;
}
static bool number(const char *v,uint64_t limit,uint64_t *out) {
    if(!v[0] || strspn(v,"0123456789")!=strlen(v))return false;
    char *end=NULL;
    errno=0;
    unsigned long long n=strtoull(v,&end,10);
    if(errno || *end || n>limit)return false;
    *out=(uint64_t)n;return true;
}
int main(int argc,char **argv) {
    uint64_t a,b,rounds;
    if(argc!=5||!number(argv[2],CPU_SETSIZE-1,&a)||!number(argv[3],CPU_SETSIZE-1,&b)
            ||a==b||!number(argv[4],1000000,&rounds)||!rounds) goto usage;
    int mode=!strcmp(argv[1],"token")?0:!strcmp(argv[1],"shared")?1:!strcmp(argv[1],"padded")?2:-1;
    if(mode<0) goto usage;
    cpu_set_t allowed;
    if(sched_getaffinity(0,sizeof(allowed),&allowed)||!CPU_ISSET(a,&allowed)||!CPU_ISSET(b,&allowed))goto usage;
    struct shared s={.rounds=rounds,.mode=mode};
    if(!atomic_is_lock_free(&s.token)) {fputs("Atómicos de 64 bits no lock-free.\n",stderr);return 1;}
    uint64_t begin=now_ns();
    if(!begin)return 1;
    s.deadline=begin+UINT64_C(2000000000);
    pthread_t th[2];struct job js[2]={{&s,0,(unsigned)a,0},{&s,1,(unsigned)b,0}};
    unsigned n=0;
    for(;n<2;n++) {
        if(pthread_create(&th[n],NULL,worker,&js[n])){
            atomic_store_explicit(&s.stop,true,memory_order_release);break;
        }
    }
    while(n==2 && atomic_load_explicit(&s.ready,memory_order_acquire)!=2 && !aborting(&s))sched_yield();
    uint64_t release=now_ns();
    atomic_store_explicit(&s.start,true,memory_order_release);
    for(unsigned i=0;i<n;i++)if(pthread_join(th[i],NULL))return 1;
    uint64_t finish=now_ns();
    if(n!=2 || aborting(&s) || !js[0].elapsed || !js[1].elapsed || !release || finish<release){
        fputs("Ensayo incompleto o afinidad/tiempo no acreditados.\n",stderr);return 1;
    }
    uint64_t c0=mode==0?atomic_load(&s.token):mode==1?atomic_load(&s.counter[0]):atomic_load(&s.padded[0][0]);
    uint64_t c1=mode==0?0:mode==1?atomic_load(&s.counter[1]):atomic_load(&s.padded[1][0]);
    if(c0!=rounds*(mode==0?2u:1u)||(mode&&c1!=rounds))return 3;
    printf("{\"modo\":\"%s\",\"rondas\":%" PRIu64 ",\"pasos\":%" PRIu64
           ",\"contadores\":[%" PRIu64 ",%" PRIu64 "],\"worker_ns\":[%" PRIu64 ",%" PRIu64
           "],\"ventana_ns\":%" PRIu64 "}\n",argv[1],rounds,rounds*2,c0,c1,
           js[0].elapsed,js[1].elapsed,finish-release);
    return 0;
usage:
    fputs("Uso: coherencia token|shared|padded CPU_A CPU_B RONDAS, CPUs permitidas distintas.\n",stderr);
    return 2;
}
