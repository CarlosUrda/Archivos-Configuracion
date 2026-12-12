#define _GNU_SOURCE
#include <errno.h>
#include <inttypes.h>
#include <pthread.h>
#include <sched.h>
#include <stdalign.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum { LINE=64, N=300000, W=2, BATCH=256, SIDE=1024 };
enum mode { SHARED, BATCHED, PRIVATE, PACKED, ALIGNED, ROWS, COLS };
static alignas(LINE) volatile uint64_t separate[LINE / sizeof(uint64_t) + 1];
static alignas(LINE) _Atomic uint64_t shared;
static uint8_t input[W][N];
static uint32_t grid[SIDE][SIDE];
struct job { int id, cpu, status; enum mode mode; uint64_t sum; };

static uint64_t ticks(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) abort();
    return (uint64_t)ts.tv_sec * UINT64_C(1000000000) + (uint64_t)ts.tv_nsec;
}

static void *run(void *arg) {
    struct job *j=arg;
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(j->cpu, &set);
    j->status=pthread_setaffinity_np(pthread_self(), sizeof(set), &set);
    if (j->status) return NULL;
    uint64_t subtotal=0;
    for (size_t i=0; i<N; i++) {
        unsigned v=input[j->id][i];
        switch (j->mode) {
        case SHARED: atomic_fetch_add_explicit(&shared, v, memory_order_relaxed); break;
        case BATCHED:
            subtotal += v;
            if ((i+1)%BATCH==0) {
                atomic_fetch_add_explicit(&shared, subtotal, memory_order_relaxed);
                subtotal=0;
            }
            break;
        case PRIVATE: subtotal += v; break;
        case PACKED: separate[j->id] += v; break;
        case ALIGNED: separate[j->id*(LINE/sizeof(uint64_t))] += v; break;
        default: abort();
        }
    }
    if (j->mode==BATCHED) atomic_fetch_add_explicit(&shared, subtotal, memory_order_relaxed);
    j->sum=subtotal;
    return NULL;
}

static int cpu_id(const char *text) {
    char *end=NULL;
    errno=0;
    long id=strtol(text, &end, 10);
    if (errno || !*text || *end || id<0 || id>=CPU_SETSIZE) return -1;
    return (int)id;
}

int main(int argc, char **argv) {
    static const char *names[] = {"shared","batched","private","packed","aligned","rows","cols"};
    if (argc!=4) return 2;
    int a=cpu_id(argv[2]), b=cpu_id(argv[3]), m=-1;
    if (a<0 || b<0 || a==b) return 2;
    for (int i=0;i<7;i++) if (!strcmp(names[i],argv[1])) m=i;
    if (m<0) return 2;
    uint64_t expected=0, total=0, start=0, elapsed=0;
    uint32_t rng=31;
    if (m==ROWS || m==COLS) {
        cpu_set_t set;
        CPU_ZERO(&set); CPU_SET(a,&set);
        if (sched_setaffinity(0,sizeof(set),&set)) return 3;
        for (size_t r=0;r<SIDE;r++) for (size_t c=0;c<SIDE;c++) {
            rng=rng*UINT32_C(1664525)+UINT32_C(1013904223);
            grid[r][c]=rng>>24;
            expected+=grid[r][c];
        }
        start=ticks();
        for (size_t i=0;i<SIDE;i++) for (size_t k=0;k<SIDE;k++)
            total+=(m==ROWS)?grid[i][k]:grid[k][i];
        elapsed=ticks()-start;
    } else {
        for (size_t w=0;w<W;w++) for (size_t i=0;i<N;i++) {
            rng=rng*UINT32_C(1664525)+UINT32_C(1013904223);
            input[w][i]=(uint8_t)(rng>>24);
            expected+=input[w][i];
        }
        pthread_t threads[W];
        struct job j[W]={{.id=0,.cpu=a,.mode=m},{.id=1,.cpu=b,.mode=m}};
        start=ticks();
        for (int i=0;i<W;i++) if (pthread_create(&threads[i],NULL,run,&j[i])) return 3;
        for (int i=0;i<W;i++) if (pthread_join(threads[i],NULL)||j[i].status) return 3;
        if (m==SHARED || m==BATCHED) total=atomic_load_explicit(&shared,memory_order_relaxed);
        if (m==PRIVATE) total=j[0].sum+j[1].sum;
        if (m==PACKED || m==ALIGNED) total=separate[0]+separate[m==PACKED?1:LINE/sizeof(uint64_t)];
        elapsed=ticks()-start;
    }
    printf("{\"ns\":%" PRIu64 ",\"sum\":%" PRIu64 ",\"expected\":%" PRIu64 "}\n",elapsed,total,expected);
    return total!=expected;
}
