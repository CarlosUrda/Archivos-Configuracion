/* SPDX-License-Identifier: MIT */
#define _GNU_SOURCE
#include <errno.h>
#include <inttypes.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include "lcd_gate.h"
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "presentation-time-client-protocol.h"
#include "xdg-shell-client-protocol.h"

enum { WIDTH=320, HEIGHT=180, STRIDE=WIDTH*4, BYTES=HEIGHT*STRIDE,
       OUTPUTS=16, SAMPLES=20000, PENDING_LIMIT=3, NS_PER_MS=1000000 };
#define NS_PER_SEC UINT64_C(1000000000)
#define SESSION_TIMEOUT_MS 5000
#define RESULT_TIMEOUT_MS 3000

struct mode {
    int32_t width, height, mhz, scale;
};
struct output {
    struct wl_output *obj;
    uint32_t id;
    struct mode current, pending;
    bool pending_dirty;
    bool entered;
    bool target;
};
struct slot { struct wl_buffer *buffer; uint32_t *pixels; bool busy; };
struct row {
    uint64_t submit, presented, seq, epoch;
    uint32_t refresh, flags, outputs;
    bool discarded;
};
struct app;
struct pending {
    struct app *app;
    struct wp_presentation_feedback *obj;
    uint32_t index;
};
struct app {
    struct wl_display *display;
    struct wl_registry *registry;
    struct wl_compositor *compositor;
    struct wl_shm *shm;
    struct xdg_wm_base *wm;
    struct wp_presentation *presentation;
    struct wl_surface *surface;
    struct xdg_surface *shell_surface;
    struct xdg_toplevel *toplevel;
    struct wl_callback *frame;
    struct wl_callback *sync;
    struct pending pending[PENDING_LIMIT];
    struct output output[OUTPUTS];
    struct slot slots[2];
    struct row rows[SAMPLES];
    uint32_t noutputs, nrows, compositor_id, shm_id, wm_id, presentation_id;
    uint32_t entered;
    unsigned countdown, elapsed_seconds, n_pending, peak_pending, pending_limit;
    const char *wanted;
    int presentation_clock, lcd_fd;
    struct lcd_gate lcd;
    char lcd_token[33];
    bool lcd_mode_event, real_lcd;
    uint64_t epoch, latest_sample;
    void *mapping;
    const char *phase, *failure_phase, *failure;
    uint64_t phase_start, phase_elapsed;
    size_t diagnostic_target;
    bool configured, closed, by_frame, pacing_selected, fixed, xrgb, have_clock, synced, failed, capturing;
};

static volatile sig_atomic_t stopped;
static void handle_stop(int signo) { (void)signo; stopped=1; }
static uint64_t ns(int clockid) {
    struct timespec t;
    if (clock_gettime(clockid, &t)<0 || t.tv_sec<0 || t.tv_nsec<0 || t.tv_nsec>=1000000000L
        || (uint64_t)t.tv_sec > (UINT64_MAX-(uint64_t)t.tv_nsec)/NS_PER_SEC)
        return UINT64_MAX;
    return (uint64_t)t.tv_sec*NS_PER_SEC+(uint64_t)t.tv_nsec;
}
static uint64_t deadline(unsigned ms) {
    uint64_t start=ns(CLOCK_MONOTONIC), span=(uint64_t)ms*NS_PER_MS;
    return start>UINT64_MAX-span ? UINT64_MAX : start+span;
}

static bool ready_output(struct output *out);

/* Diagnostics are out of band and written once; no logging on presentation callbacks. */
static void enter_phase(struct app *a, const char *phase) {
    a->phase=phase;
    a->phase_start=ns(CLOCK_MONOTONIC);
}
static bool reject(struct app *a, const char *reason) {
    if (!a->failure) {
        uint64_t now=ns(CLOCK_MONOTONIC);
        a->failure=reason;
        a->failure_phase=a->phase;
        a->phase_elapsed=(now!=UINT64_MAX && now>=a->phase_start) ?
                         (now-a->phase_start)/NS_PER_MS : UINT64_MAX;
    }
    return false;
}
static const char *state_failure(struct app *a, const char *fallback) {
    if (a->closed) return "surface_closed";
    if (stopped) return "signal";
    return fallback;
}
static bool placement_ready(struct app *a, size_t target) {
    uint32_t mask=a->entered;
    if (mask!=(1u<<target))
        return reject(a, !mask?"membership_empty":
                         (mask&(mask-1u))?"membership_multiple":"membership_other");
    if (a->frame) return reject(a,"initial_frame_pending");
    if (a->output[target].pending_dirty) return reject(a,"mode_batch_incomplete");
    if (!ready_output(&a->output[target])) return reject(a,"mode_invalid");
    return true;
}
static void report_failure(const struct app *a) {
    /* Registry-local aliases represented by bit positions. No connector names or EDID. */
    uint32_t target=a->diagnostic_target<OUTPUTS?(1u<<a->diagnostic_target):0u;
    fprintf(stderr,"diagnostico=1 fase=%s causa=%s objetivo_mask=0x%04"PRIx32
            " actual_mask=0x%04"PRIx32" filas=%"PRIu32" pendientes=%u pico=%u",
            a->failure_phase,a->failure,target,a->entered,a->nrows,a->n_pending,a->peak_pending);
    if (a->phase_elapsed!=UINT64_MAX) fprintf(stderr," fase_ms=%"PRIu64,a->phase_elapsed);
    fputs("; descarta stdout\n",stderr);
}

static void ping(void *p, struct xdg_wm_base *wm, uint32_t serial) {
    (void)p; xdg_wm_base_pong(wm, serial);
}
static const struct xdg_wm_base_listener wm_events={.ping=ping};
static void shm_format(void *data, struct wl_shm *shm, uint32_t format) {
    (void)shm;
    if (format==WL_SHM_FORMAT_XRGB8888) ((struct app *)data)->xrgb=true;
}
static const struct wl_shm_listener shm_events={.format=shm_format};
static void clock_id(void *data, struct wp_presentation *p, uint32_t id) {
    (void)p;
    struct app *a=data;
    /* This prototype only certifies a timestamp from a known common clock. */
    if (id!=CLOCK_MONOTONIC) { a->failed=true; reject(a,"presentation_clock"); return; }
    a->presentation_clock=(int)id;
    a->have_clock=true;
}
static const struct wp_presentation_listener presentation_events={.clock_id=clock_id};
static void out_geometry(void *data, struct wl_output *o, int32_t x, int32_t y,
                         int32_t w, int32_t h, int32_t subpixel, const char *make,
                         const char *model, int32_t transform) {
    (void)data;(void)o;(void)x;(void)y;(void)w;(void)h;(void)subpixel;
    (void)make;(void)model;(void)transform;
}
static struct output *find_out(struct app *a, struct wl_output *wl) {
    for (uint32_t i=0;i<a->noutputs;i++) if (a->output[i].obj==wl) return &a->output[i];
    return NULL;
}
static bool valid_mode(struct mode m) {
    return m.width>0 && m.height>0 && m.mhz>=10000 && m.mhz<=1000000 && m.scale>0;
}
static bool same_mode(struct mode a, struct mode b) {
    return a.width==b.width && a.height==b.height && a.mhz==b.mhz && a.scale==b.scale;
}
static bool ready_output(struct output *out) {
    return !out->pending_dirty && valid_mode(out->current);
}
static void out_mode(void *data, struct wl_output *o, uint32_t flags,
                     int32_t width, int32_t height, int32_t refresh) {
    struct output *out=find_out(data,o);
    if (!out || !(flags&WL_OUTPUT_MODE_CURRENT)) return;
    if (out->target && ((struct app *)data)->lcd.confirmed) ((struct app *)data)->lcd_mode_event=true;
    out->pending.width=width;
    out->pending.height=height;
    out->pending.mhz=refresh;
    out->pending_dirty=true;
}
static void out_done(void *data, struct wl_output *o) {
    struct app *a=data;
    struct output *out=find_out(a,o);
    if (!out || !out->pending_dirty) return;
    /* done publishes the complete batch, including unchanged attributes. */
    if (a->capturing && out->target && !same_mode(out->current,out->pending)) {
        a->failed=true; reject(a,"mode_changed");
    }
    out->current=out->pending;
    out->pending_dirty=false;
}
static void out_scale(void *p, struct wl_output *o, int32_t scale) {
    struct output *out=find_out(p,o);
    if (!out) return;
    if (out->target && ((struct app *)p)->lcd.confirmed) ((struct app *)p)->lcd_mode_event=true;
    out->pending.scale=scale;
    out->pending_dirty=true;
}
static void out_name(void *data, struct wl_output *o, const char *name) {
    struct app *a=data;
    struct output *out=find_out(a,o);
    if (out) out->target=(strcmp(name,a->wanted)==0);
}
static void out_desc(void *p, struct wl_output *o, const char *s) {(void)p;(void)o;(void)s;}
static const struct wl_output_listener output_events={
    .geometry=out_geometry,.mode=out_mode,.done=out_done,.scale=out_scale,
    .name=out_name,.description=out_desc
};

static void global(void *data, struct wl_registry *r, uint32_t name,
                   const char *interface, uint32_t version) {
    struct app *a=data;
    if (!strcmp(interface,"wl_compositor") && version>=4 && !a->compositor) {
        a->compositor=wl_registry_bind(r,name,&wl_compositor_interface,4); a->compositor_id=name;
    } else if (!strcmp(interface,"wl_shm") && !a->shm) {
        a->shm=wl_registry_bind(r,name,&wl_shm_interface,1);a->shm_id=name;
        if (!a->shm || wl_shm_add_listener(a->shm,&shm_events,a)<0) a->failed=true;
    } else if (!strcmp(interface,"xdg_wm_base") && !a->wm) {
        a->wm=wl_registry_bind(r,name,&xdg_wm_base_interface,1);a->wm_id=name;
        if (!a->wm || xdg_wm_base_add_listener(a->wm,&wm_events,a)<0) a->failed=true;
    } else if (!strcmp(interface,"wp_presentation") && !a->presentation) {
        a->presentation=wl_registry_bind(r,name,&wp_presentation_interface,version>=2?2:1);a->presentation_id=name;
        if (!a->presentation || wp_presentation_add_listener(a->presentation,&presentation_events,a)<0) a->failed=true;
    } else if (!strcmp(interface,"wl_output")) {
        /* Unknown outputs cannot be silently ignored in attribution. */
        if (version<4 || a->noutputs>=OUTPUTS || a->capturing) { a->failed=true; reject(a,"output_global_unusable"); return; }
        struct output *o=&a->output[a->noutputs++];
        o->id=name;
        /* wl_output.scale defaults to 1 if not explicitly advertised. */
        o->pending.scale=1;
        o->obj=wl_registry_bind(r,name,&wl_output_interface,4);
        if (!o->obj || wl_output_add_listener(o->obj,&output_events,a)<0) a->failed=true;
    }
}
static void global_removed(void *data, struct wl_registry *r, uint32_t name) {
    (void)r;
    struct app *a=data;
    if (name==a->compositor_id || name==a->shm_id || name==a->wm_id || name==a->presentation_id)
        { a->failed=true; reject(a,"global_removed"); }
    for (uint32_t i=0; i<a->noutputs; i++) if (a->output[i].id==name) {
        a->failed=true; reject(a,"output_removed");
    }
}
static const struct wl_registry_listener registry_events={.global=global,.global_remove=global_removed};

static void membership(struct app *a, struct wl_output *o, bool enter) {
    struct output *out=find_out(a,o);
    if (!out) { a->failed=true; reject(a,"membership_unknown_output"); return; }
    if (out->entered==enter) return;
    out->entered=enter;
    uint32_t mask=1u<<(unsigned)(out-a->output);
    if (enter) a->entered|=mask; else a->entered&=~mask;
    a->epoch++;
}
static void enter(void *p, struct wl_surface *s, struct wl_output *o) {(void)s;membership(p,o,true);}
static void leave(void *p, struct wl_surface *s, struct wl_output *o) {(void)s;membership(p,o,false);}
static const struct wl_surface_listener surface_events={.enter=enter,.leave=leave};
static void configured(void *p, struct xdg_surface *s, uint32_t serial) {
    xdg_surface_ack_configure(s,serial); ((struct app *)p)->configured=true;
}
static const struct xdg_surface_listener shell_events={.configure=configured};
static void top_conf(void *p, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *states) {
    (void)p;(void)t;(void)w;(void)h;(void)states;
}
static void top_close(void *p, struct xdg_toplevel *t) {
    (void)t;
    struct app *a=p;
    a->closed=true;
    reject(a,"surface_closed");
}
static const struct xdg_toplevel_listener top_events={.configure=top_conf,.close=top_close};
static void buffer_done(void *p, struct wl_buffer *b) {(void)b;((struct slot *)p)->busy=false;}
static const struct wl_buffer_listener buffer_events={.release=buffer_done};
static void frame_done(void *p, struct wl_callback *cb, uint32_t millis) {
    (void)millis; wl_callback_destroy(cb); ((struct app *)p)->frame=NULL;
}
static const struct wl_callback_listener frame_events={.done=frame_done};
static void sync_done(void *p, struct wl_callback *cb, uint32_t serial) {
    (void)serial; wl_callback_destroy(cb); struct app *a=p; a->sync=NULL;a->synced=true;
}
static const struct wl_callback_listener sync_events={.done=sync_done};

static void feedback_output(void *p, struct wp_presentation_feedback *feedback, struct wl_output *o) {
    /* Attribution is limited to the exact surface's enter/leave membership;
       KWin 6.6.7 may not provide sync_output. A contradictory report is unknown. */
    (void)feedback;
    struct pending *pending=p;
    struct app *a=pending->app;
    struct row *r=&a->rows[pending->index];
    struct output *out=find_out(a,o);
    if (!out || !(r->outputs & (1u<<(unsigned)(out-a->output)))) r->outputs=0;
}
static void feedback_finish(struct pending *pending, struct wp_presentation_feedback *f) {
    struct app *a=pending->app;
    struct row *r=&a->rows[pending->index];
    if (r->epoch!=a->epoch) r->outputs=0;
    wp_presentation_feedback_destroy(f);
    pending->obj=NULL;
    a->n_pending--;
}
static void feedback_presented(void *p, struct wp_presentation_feedback *f,
                               uint32_t hi, uint32_t lo, uint32_t nsec, uint32_t refresh,
                               uint32_t seq_hi, uint32_t seq_lo, uint32_t flags) {
    struct pending *pending=p;
    struct app *a=pending->app;
    struct row *r=&a->rows[pending->index];
    uint64_t sec=((uint64_t)hi<<32)|lo;
    if (nsec>=NS_PER_SEC || sec>(UINT64_MAX-nsec)/NS_PER_SEC) { a->failed=true; reject(a,"timestamp_invalid"); }
    else {
        r->presented=sec*NS_PER_SEC+nsec;
        if (r->presented<r->submit) { a->failed=true; reject(a,"timestamp_before_submit"); }
    }
    r->refresh=refresh;r->flags=flags;r->seq=((uint64_t)seq_hi<<32)|seq_lo;
    /* Pinned protocol recognizes four flags; don't silently drop extensions. */
    if (flags & ~UINT32_C(0x0f)) { a->failed=true; reject(a,"flags_unknown"); }
    feedback_finish(pending,f);
}
static void feedback_discarded(void *p, struct wp_presentation_feedback *f) {
    struct pending *pending=p;
    pending->app->rows[pending->index].discarded=true;
    feedback_finish(pending,f);
}
static const struct wp_presentation_feedback_listener feedback_events={
    .sync_output=feedback_output,.presented=feedback_presented,.discarded=feedback_discarded
};

static int dispatch_until_event(struct app *a, uint64_t end) {
    if (a->failed || a->closed || stopped) return -1;
    int queued=wl_display_dispatch_pending(a->display);
    if (queued<0 || a->failed || a->closed || stopped) return -1;
    if (queued>0) return 1;
    if (wl_display_prepare_read(a->display)!=0)
        return -1; /* single-threaded event loop: no other reader or dispatcher */
    int flush=wl_display_flush(a->display);
    if (flush<0 && errno!=EAGAIN) { wl_display_cancel_read(a->display); reject(a,"wayland_flush"); return -1; }
    uint64_t now=ns(CLOCK_MONOTONIC);
    if (now>=end) { wl_display_cancel_read(a->display); return 0; }
    uint64_t delta=end-now;
    uint64_t ms=delta/NS_PER_MS+(delta%NS_PER_MS!=0);
    struct pollfd fd={.fd=wl_display_get_fd(a->display),.events=(short)(POLLIN|(flush<0?POLLOUT:0))};
    int ready=poll(&fd,1,ms>1000?1000:(int)ms);
    if (ready<0 && errno==EINTR && !stopped) { wl_display_cancel_read(a->display); return 1; }
    if (ready<0 || stopped || (fd.revents&(POLLERR|POLLHUP|POLLNVAL))) {
        wl_display_cancel_read(a->display);return -1;
    }
    if (!(fd.revents&POLLIN)) {
        wl_display_cancel_read(a->display);return 1;
    }
    if (wl_display_read_events(a->display)<0) return -1;
    if (wl_display_dispatch_pending(a->display)<0 || a->failed || a->closed || stopped) return -1;
    return 1;
}

static bool wait_flag(struct app *a, const bool *ready, uint64_t end) {
    while (!*ready) {
        if (ns(CLOCK_MONOTONIC)>=end || dispatch_until_event(a,end)<=0) return false;
    }
    return !a->failed && !a->closed && !stopped;
}
static bool sync_before(struct app *a, uint64_t end) {
    a->synced=false;
    a->sync=wl_display_sync(a->display);
    return a->sync && wl_callback_add_listener(a->sync,&sync_events,a)==0
        && wait_flag(a,&a->synced,end);
}
static bool bounded_sync(struct app *a) {
    return sync_before(a,deadline(SESSION_TIMEOUT_MS));
}
static int lcd_drain(struct app *a, size_t target) {
    for (;;) {
        char packet[48];
        ssize_t n=recv(a->lcd_fd,packet,sizeof(packet),MSG_DONTWAIT|MSG_TRUNC);
        if (n<0 && (errno==EAGAIN || errno==EWOULDBLOCK)) return 0;
        if (n<0 && errno==EINTR && !stopped) continue;
        bool exact=n==39 && memcmp(packet,"LCD-OK!",7)==0
            && memcmp(packet+7,a->lcd_token,32)==0;
        enum lcd_state state=lcd_step(&a->lcd,ns(CLOCK_MONOTONIC),
            exact?LCD_EXACT_ACK:LCD_INVALID_ACK,
            a->entered==(1u<<target),ready_output(&a->output[target]),false,a->frame!=NULL);
        if (state==LCD_REJECT) return -1;
    }
}
static bool lcd_session(struct app *a,size_t target) {
    uint64_t stamp=ns(CLOCK_MONOTONIC);
    if (!lcd_init(&a->lcd,stamp)) return reject(a,"lcd_clock");
    unsigned char entropy[16];
    if (getrandom(entropy,sizeof(entropy),GRND_NONBLOCK)!=(ssize_t)sizeof(entropy))
        return reject(a,"lcd_nonce");
    const char *hex="0123456789abcdef";
    for (size_t i=0;i<sizeof(entropy);i++) {
        a->lcd_token[2*i]=hex[entropy[i]>>4];
        a->lcd_token[2*i+1]=hex[entropy[i]&15u];
    }
    a->lcd_token[32]='\0';
    fprintf(stderr,"LCD_LISTA %s\n",a->lcd_token);
    fflush(stderr);
    bool acknowledged=false;
    uint64_t epoch=0;
    for (;;) {
        if (lcd_drain(a,target)<0) return reject(a,"lcd_packet");
        if (!acknowledged && a->lcd.confirmed) { acknowledged=true; epoch=a->epoch; }
        uint64_t now=ns(CLOCK_MONOTONIC);
        if (acknowledged && (a->epoch!=epoch || a->lcd_mode_event))
            return reject(a,"lcd_discontinuidad");
        if (now>=a->lcd.end && acknowledged && !a->synced) {
            if (!sync_before(a,a->lcd.final)) return reject(a,"lcd_sincronizacion");
            if (lcd_drain(a,target)<0) return reject(a,"lcd_packet");
            now=ns(CLOCK_MONOTONIC);
        }
        if (acknowledged && (a->epoch!=epoch || a->lcd_mode_event))
            return reject(a,"lcd_discontinuidad");
        enum lcd_state state=lcd_step(&a->lcd,now,LCD_OBSERVE,
            a->entered==(1u<<target),ready_output(&a->output[target]),a->synced,a->frame!=NULL);
        if (state==LCD_ADMIT) return true;
        if (state==LCD_REJECT) return reject(a,acknowledged?"lcd_retenido":"lcd_sin_acuse");
        uint64_t limit=now<a->lcd.end?a->lcd.end:a->lcd.final;
        uint64_t tick=UINT64_C(25000000);
        if (limit-now>tick) limit=now+tick;
        if (dispatch_until_event(a,limit)<0) return reject(a,state_failure(a,"lcd_dispatch"));
    }
}
static bool make_buffers(struct app *a) {
    int fd=memfd_create("presentacion-sintetica",MFD_CLOEXEC);
    if (fd<0) return false;
    if (ftruncate(fd,2*BYTES)<0) {close(fd);return false;}
    a->mapping=mmap(NULL,2*BYTES,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);
    if (a->mapping==MAP_FAILED) { close(fd);return false; }
    struct wl_shm_pool *pool=wl_shm_create_pool(a->shm,fd,2*BYTES);
    close(fd);
    if (!pool) return false;
    bool ok=true;
    for (unsigned i=0;i<2;i++) {
        struct slot *s=&a->slots[i];
        s->pixels=(uint32_t *)((char *)a->mapping+i*BYTES);
        s->buffer=wl_shm_pool_create_buffer(pool,(int)i*BYTES,WIDTH,HEIGHT,STRIDE,WL_SHM_FORMAT_XRGB8888);
        if (!s->buffer || wl_buffer_add_listener(s->buffer,&buffer_events,s)<0) {ok=false;break;}
    }
    wl_shm_pool_destroy(pool);
    return ok;
}
static struct slot *free_slot(struct app *a) {
    for (unsigned i=0;i<2;i++) if (!a->slots[i].busy) return &a->slots[i];
    return NULL;
}
static bool draw(struct app *a, bool measure) {
    struct slot *s=free_slot(a);
    if (!s || a->n_pending>=a->pending_limit || a->frame || a->nrows>=SAMPLES) return false;
    uint32_t color=(a->nrows%2)?0xff557765:0xff354954;
    for (unsigned i=0;i<WIDTH*HEIGHT;i++) s->pixels[i]=color;
    a->frame=wl_surface_frame(a->surface);
    if (!a->frame || wl_callback_add_listener(a->frame,&frame_events,a)<0) return false;
    if (measure) {
        struct pending *entry=NULL;
        for (size_t i=0;i<PENDING_LIMIT;i++)
            if (!a->pending[i].obj) {entry=&a->pending[i];break;}
        if (!entry) return false;
        entry->app=a; entry->index=a->nrows;
        entry->obj=wp_presentation_feedback(a->presentation,a->surface);
        if (!entry->obj || wp_presentation_feedback_add_listener(entry->obj,&feedback_events,entry)<0)
            return false;
        a->n_pending++;
        if (a->n_pending>a->peak_pending) a->peak_pending=a->n_pending;
        struct row *r=&a->rows[a->nrows];
        r->epoch=a->epoch;r->outputs=a->entered;
    }
    wl_surface_attach(a->surface,s->buffer,0,0);
    wl_surface_damage_buffer(a->surface,0,0,WIDTH,HEIGHT);
    s->busy=true;
    if (measure) {
        a->rows[a->nrows].submit=ns(a->presentation_clock);
        a->latest_sample=a->rows[a->nrows].submit;
        if (a->latest_sample==UINT64_MAX) return false;
        a->nrows++;
    }
    wl_surface_commit(a->surface);
    int flush=wl_display_flush(a->display);
    return flush>=0 || (!measure && errno==EAGAIN);
}

static size_t target_index(struct app *a) {
    size_t i=0;
    while (i<a->noutputs && !a->output[i].target) i++;
    if (i==a->noutputs) return OUTPUTS;
    for (size_t j=i+1;j<a->noutputs;j++) if (a->output[j].target) return OUTPUTS;
    return i;
}
static bool emit_row(const struct row *r, uint32_t commit, size_t target) {
    printf("{\"commit\":%"PRIu32",\"kind\":\"%s\",\"outputs\":[",
           commit,r->discarded?"discarded":"presented");
    const char *comma="";
    for (size_t j=0;j<OUTPUTS;j++) if (r->outputs&(1u<<j)) {
        if (j==target) printf("%s\"OBJETIVO\"",comma);
        else printf("%s\"OTRA%zu\"",comma,j);
        comma=",";
    }
    printf("],\"output_epoch\":%"PRIu64",\"submit_ns\":%"PRIu64,r->epoch,r->submit);
    if (!r->discarded) {
        struct flag {uint32_t bit;const char *name;};
        const struct flag flags[]={
            {WP_PRESENTATION_FEEDBACK_KIND_VSYNC,"vsync"},
            {WP_PRESENTATION_FEEDBACK_KIND_HW_CLOCK,"hw_clock"},
            {WP_PRESENTATION_FEEDBACK_KIND_HW_COMPLETION,"hw_completion"},
            {WP_PRESENTATION_FEEDBACK_KIND_ZERO_COPY,"zero_copy"}
        };
        printf(",\"presented_ns\":%"PRIu64",\"refresh_ns\":%"PRIu32",\"seq\":%"PRIu64",\"flags\":[",
               r->presented,r->refresh,r->seq);
        comma="";
        for (size_t j=0;j<sizeof(flags)/sizeof(flags[0]);j++) if (r->flags&flags[j].bit) {
            printf("%s\"%s\"",comma,flags[j].name);comma=",";
        }
        printf("]");
    }
    return puts("}")>=0;
}
static bool emit(struct app *a, size_t target) {
    uint32_t attributable=0;
    for (uint32_t i=0;i<a->nrows;i++)
        if (!a->rows[i].discarded && a->rows[i].outputs==(1u<<target)) attributable++;
    if (!attributable) return reject(a,"no_attributable_presentation");
    printf("{\"schema\":1,\"output\":\"OBJETIVO\",\"nominal_millihz\":%"PRId32
           ",\"fixed_refresh\":%s,\"submit_clock_matches\":true",
           a->output[target].current.mhz,a->fixed?"true":"false");
    if (a->pacing_selected) printf(",\"pacing\":\"%s\",\"max_pending_feedbacks\":%u",
                                   a->by_frame?"frame":"feedback",a->peak_pending);
    puts("}");
    for (uint32_t i=0;i<a->nrows;i++) if (!emit_row(&a->rows[i],i+1,target)) return false;
    return fflush(stdout)==0 && !ferror(stdout);
}

static bool run(struct app *a) {
    /* Keep this executable explicit: never attach to an implicit session. */
    a->diagnostic_target=OUTPUTS;
    enter_phase(a,"conexion");
    const char *socket=getenv("WAYLAND_DISPLAY");
    const char *root=getenv("XDG_RUNTIME_DIR");
    struct stat runtime, endpoint;
    char address[4096];
    bool local_name=socket && *socket && !strchr(socket,'/')
                    && strcmp(socket,".") && strcmp(socket,"..");
    for (const char *c=local_name?socket:""; *c; ++c) {
        if (!((*c>='a' && *c<='z') || (*c>='A' && *c<='Z')
              || (*c>='0' && *c<='9') || *c=='-' || *c=='_' || *c=='.'))
            local_name=false;
    }
    int written=root&&local_name?snprintf(address,sizeof(address),"%s/%s",root,socket):0;
    struct sockaddr_un channel;
    struct ucred peer;
    int type=0;
    socklen_t slen=sizeof(type), plen=sizeof(peer), clen=sizeof(channel);
    if (!local_name || getenv("WAYLAND_SOCKET") ||
        (!a->real_lcd && (strcmp(socket,"prueba-wayland") ||
                         (strcmp(a->wanted,"PRUEBA-1") &&
                          (a->lcd_fd || strcmp(a->wanted,"PRUEBA-2"))))) ||
        (a->real_lcd && !strcmp(socket,"prueba-wayland")) ||
        !root || root[0]!='/' || written<=0 || (size_t)written>=sizeof(channel.sun_path)
        || lstat(root,&runtime)<0 || !S_ISDIR(runtime.st_mode) || runtime.st_uid!=geteuid()
        || (runtime.st_mode&077)!=0 || lstat(address,&endpoint)<0
        || !S_ISSOCK(endpoint.st_mode) || endpoint.st_uid!=geteuid()
        || (a->lcd_fd &&
            (getsockname(a->lcd_fd,(struct sockaddr *)&channel,&clen)<0 || channel.sun_family!=AF_UNIX
             || getsockopt(a->lcd_fd,SOL_SOCKET,SO_TYPE,&type,&slen)<0 || type!=SOCK_SEQPACKET
             || getsockopt(a->lcd_fd,SOL_SOCKET,SO_PEERCRED,&peer,&plen)<0 || peer.uid!=geteuid())))
        return reject(a,a->real_lcd?"sesion_lcd_no_acreditada":"banco_privado_no_acreditado");
    a->display=wl_display_connect(address);
    if (!a->display) return false;
    if (a->real_lcd) {
        plen=sizeof(peer);
        if (getsockopt(wl_display_get_fd(a->display),SOL_SOCKET,SO_PEERCRED,&peer,&plen)<0
            || peer.uid!=geteuid())
            return reject(a,"sesion_lcd_no_acreditada");
    }
    a->registry=wl_display_get_registry(a->display);
    if (!a->registry || wl_registry_add_listener(a->registry,&registry_events,a)<0
        || !bounded_sync(a) || !bounded_sync(a)
        || !a->compositor || !a->shm || !a->wm || !a->presentation
        || !a->have_clock || !a->xrgb) return false;
    size_t target=target_index(a);
    a->diagnostic_target=target;
    if (target>=OUTPUTS) return reject(a,"target_missing_or_ambiguous");
    if (!ready_output(&a->output[target])) return reject(a,
        a->output[target].pending_dirty?"mode_batch_incomplete":"mode_invalid");
    enter_phase(a,"preparacion");
    a->surface=wl_compositor_create_surface(a->compositor);
    if (!a->surface || wl_surface_add_listener(a->surface,&surface_events,a)<0) return false;
    a->shell_surface=xdg_wm_base_get_xdg_surface(a->wm,a->surface);
    if (!a->shell_surface || xdg_surface_add_listener(a->shell_surface,&shell_events,a)<0) return false;
    a->toplevel=xdg_surface_get_toplevel(a->shell_surface);
    if (!a->toplevel || xdg_toplevel_add_listener(a->toplevel,&top_events,a)<0) return false;
    xdg_toplevel_set_title(a->toplevel,a->real_lcd?"Prueba de latencia — LCD eDP-1":
                           "Cadencia Wayland — ventana sintética");
    xdg_toplevel_set_app_id(a->toplevel,"presentacion-sintetica");
    xdg_toplevel_set_min_size(a->toplevel,WIDTH,HEIGHT);
    xdg_toplevel_set_max_size(a->toplevel,WIDTH,HEIGHT);
    wl_surface_commit(a->surface);
    if (!wait_flag(a,&a->configured,deadline(SESSION_TIMEOUT_MS))
        || !make_buffers(a) || !draw(a,false)) return false;
    if (a->lcd_fd) {
        enter_phase(a,"colocacion");
        a->synced=false;
        if (!lcd_session(a,target)) return false;
    } else {
        fprintf(stderr,"Coloca la ventana enteramente en la pantalla elegida (%u s).\n",a->countdown);
        enter_phase(a,"colocacion");
        uint64_t start=deadline(a->countdown*1000u);
        while (ns(CLOCK_MONOTONIC)<start)
            if (dispatch_until_event(a,start)<0) return reject(a,state_failure(a,"wayland_dispatch"));
    }
    if (!placement_ready(a,target)) return false;
    if (!a->lcd_fd && !strcmp(a->wanted,"PRUEBA-2"))
        return reject(a,"target_missing_or_ambiguous");
    enter_phase(a,"captura");
    a->capturing=true;
    uint64_t end=deadline(a->elapsed_seconds*1000u), last_progress=ns(CLOCK_MONOTONIC);
    while (ns(CLOCK_MONOTONIC)<end) {
        if (!a->frame && a->n_pending<a->pending_limit && free_slot(a)) {
            if (!draw(a,true)) return reject(a,"submit_failed");
            last_progress=a->latest_sample;
        }
        uint64_t guard=last_progress+(uint64_t)RESULT_TIMEOUT_MS*NS_PER_MS;
        bool pending_deadline=false;
        for (size_t j=0;j<PENDING_LIMIT;j++) if (a->pending[j].obj) {
            uint64_t bound=a->rows[a->pending[j].index].submit+(uint64_t)RESULT_TIMEOUT_MS*NS_PER_MS;
            if (bound<=guard) {guard=bound; pending_deadline=true;}
        }
        if (ns(CLOCK_MONOTONIC)>=guard)
            return reject(a,pending_deadline?"feedback_timeout":"progress_timeout");
        if (dispatch_until_event(a,guard<end?guard:end)<0)
            return reject(a,state_failure(a,"wayland_dispatch"));
    }
    enter_phase(a,"drenaje");
    uint64_t drain=deadline(RESULT_TIMEOUT_MS);
    while (a->n_pending) {
        if (ns(CLOCK_MONOTONIC)>=drain) return reject(a,"drain_timeout");
        int activity=dispatch_until_event(a,drain);
        if (activity<=0) return reject(a,activity==0?"drain_timeout":state_failure(a,"wayland_dispatch"));
    }
    /* Process queued output batches while the capture is still guarded. */
    enter_phase(a,"sincronizacion");
    if (a->failed || a->closed || stopped || !bounded_sync(a)
        || a->failed || a->closed || stopped) return reject(a,state_failure(a,"final_sync_failed"));
    if (!ready_output(&a->output[target])) return reject(a,
        a->output[target].pending_dirty?"mode_batch_incomplete":"mode_invalid");
    enter_phase(a,"emision");
    if (!emit(a,target)) return reject(a,"stdout_failed");
    return true;
}

static bool number(const char *text, unsigned min, unsigned max, unsigned *out) {
    if (!*text) return false;
    unsigned n=0;
    for (;*text;text++) {
        if (*text<'0'||*text>'9'||n>max) return false;
        n=n*10u+(unsigned)(*text-'0');
    }
    if (n<min||n>max) return false;
    *out=n;return true;
}
static void cleanup(struct app *a) {
    if (a->display) {
        for (size_t i=0;i<PENDING_LIMIT;i++) if (a->pending[i].obj)
            wp_presentation_feedback_destroy(a->pending[i].obj);
        if (a->frame) wl_callback_destroy(a->frame);
        if (a->sync) wl_callback_destroy(a->sync);
        if (a->toplevel) xdg_toplevel_destroy(a->toplevel);
        if (a->shell_surface) xdg_surface_destroy(a->shell_surface);
        if (a->surface) wl_surface_destroy(a->surface);
        for (size_t i=0;i<2;i++) if (a->slots[i].buffer) wl_buffer_destroy(a->slots[i].buffer);
        for (uint32_t i=0;i<a->noutputs;i++) if (a->output[i].obj) wl_output_destroy(a->output[i].obj);
        if (a->presentation) wp_presentation_destroy(a->presentation);
        if (a->wm) xdg_wm_base_destroy(a->wm);
        if (a->shm) wl_shm_destroy(a->shm);
        if (a->compositor) wl_compositor_destroy(a->compositor);
        if (a->registry) wl_registry_destroy(a->registry);
        wl_display_disconnect(a->display);
    }
    if (a->mapping && a->mapping!=MAP_FAILED) munmap(a->mapping,2*BYTES);
}
static void usage(FILE *stream) {
    fputs("Uso: capturar-presentacion --salida CONECTOR --segundos 1..15 --espera 8 --lcd-fd FD [--frecuencia-fija-verificada] [--ritmo feedback|frame] [--lcd-real]\n"
          "Sólo banco legado privado: --salida PRUEBA-1 --segundos 1..15 --espera 1..30 sin --lcd-fd ni --lcd-real.\n",stream);
}
int main(int argc, char **argv) {
    if (argc==2 && !strcmp(argv[1],"--help")) {usage(stdout);return 0;}
    struct app *a=calloc(1,sizeof(*a));
    if (!a) return 2;
    bool fail=false;
    unsigned lcd_fd=0;
    for (int i=1;i<argc&&!fail;i++) {
        if (!strcmp(argv[i],"--lcd-real") && !a->real_lcd) a->real_lcd=true;
        else if (!strcmp(argv[i],"--frecuencia-fija-verificada") && !a->fixed) a->fixed=true;
        else if (!strcmp(argv[i],"--lcd-fd") && !lcd_fd && i+1<argc)
            fail=!number(argv[++i],3,4096,&lcd_fd);
        else if (!strcmp(argv[i],"--ritmo") && !a->pacing_selected && i+1<argc) {
            const char *mode=argv[++i];
            a->pacing_selected=true;
            a->by_frame=!strcmp(mode,"frame");
            if (!a->by_frame && strcmp(mode,"feedback")) fail=true;
        }
        else if (!strcmp(argv[i],"--salida") && !a->wanted && i+1<argc) a->wanted=argv[++i];
        else if (!strcmp(argv[i],"--segundos") && !a->elapsed_seconds && i+1<argc)
            fail=!number(argv[++i],1,15,&a->elapsed_seconds);
        else if (!strcmp(argv[i],"--espera") && !a->countdown && i+1<argc)
            fail=!number(argv[++i],1,30,&a->countdown);
        else fail=true;
    }
    if (fail || !a->wanted || !*a->wanted || strlen(a->wanted)>64
        || !a->elapsed_seconds || !a->countdown || (lcd_fd && a->countdown!=8)
        || (a->real_lcd && (!lcd_fd || strcmp(a->wanted,"eDP-1") || a->elapsed_seconds!=1 ||
                            !a->pacing_selected || a->by_frame || a->fixed))) {
        usage(stderr); free(a);return 2;
    }
    a->lcd_fd=(int)lcd_fd;
    a->pending_limit=a->by_frame?PENDING_LIMIT:1;
    struct sigaction action={.sa_handler=handle_stop};
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGINT,&action,NULL)<0 || sigaction(SIGTERM,&action,NULL)<0
        || signal(SIGPIPE,SIG_IGN)==SIG_ERR) {free(a);return 2;}
    bool ok=run(a);
    if (!ok) {
        reject(a,state_failure(a,"setup_failed"));
        report_failure(a);
    }
    cleanup(a);free(a);
    return ok?0:2;
}
