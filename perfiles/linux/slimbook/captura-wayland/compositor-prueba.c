/* SPDX-License-Identifier: MIT */
/* Test fixture, not a compositor for normal use. One private client/socket. */
#define _POSIX_C_SOURCE 200809L
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wayland-server.h>
#include "presentation-time-server-protocol.h"
#include "xdg-shell-server-protocol.h"

enum variant { BASE, HANG, RESOLUTION, REFRESH, SCALE, REPEAT, ATOMIC, INCOMPLETE, SLOW, EMPTY, OTHER, MULTI, FIRST_FRAME, PLACEMENT_BATCH, ALL_DISCARD, PROGRESS, BAD_FLAGS, BAD_BOTH, CLOSE_FIRST, CLOSE_LAST, CLOSE_ONLY };
static const char *names[]={"base","hang","resolution","refresh","scale","repeat","atomic","incomplete","slow","empty","other","multi","first-frame","placement-batch","all-discard","progress","bad-flags","bad-both","close-first","close-last","close-only"};

struct fake {
    struct wl_display *display;
    struct wl_resource *output,*second,*shell,*top,*buffer,*cb,*feedback;
    unsigned submitted;
    bool configured,entered;
    enum variant scenario;
};
static void destroy(struct wl_client *c, struct wl_resource *r) {(void)c;wl_resource_destroy(r);}
static void noop_xy(struct wl_client *c, struct wl_resource *r,int32_t x,int32_t y)
{(void)c;(void)r;(void)x;(void)y;}
static void noop_box(struct wl_client *c, struct wl_resource *r,int32_t x,int32_t y,int32_t w,int32_t h)
{(void)c;(void)r;(void)x;(void)y;(void)w;(void)h;}
static void noop_text(struct wl_client *c, struct wl_resource *r,const char *s)
{(void)c;(void)r;(void)s;}
static void ack(struct wl_client *c, struct wl_resource *r,uint32_t serial)
{(void)c;(void)r;(void)serial;}
static void attach(struct wl_client *c, struct wl_resource *r,struct wl_resource *b,int32_t x,int32_t y) {
    (void)c;(void)x;(void)y;
    ((struct fake *)wl_resource_get_user_data(r))->buffer=b;
}
static void frame(struct wl_client *c, struct wl_resource *r,uint32_t id) {
    struct fake *f=wl_resource_get_user_data(r);
    f->cb=wl_resource_create(c,&wl_callback_interface,1,id);
    if (!f->cb) wl_client_post_no_memory(c);
}
struct later {
    struct wl_listener destroyed;
    struct wl_resource *feedback;
    struct wl_event_source *timer;
    struct timespec time;
    bool discarded;
    enum variant scenario;
};
static void result_gone(struct wl_listener *listener,void *data) {
    (void)data;
    struct later *event=wl_container_of(listener,event,destroyed);
    if (event->timer) wl_event_source_remove(event->timer);
    free(event);
}
static int report_result(void *data) {
    struct later *e=data;
    if (e->discarded) wp_presentation_feedback_send_discarded(e->feedback);
    else wp_presentation_feedback_send_presented(e->feedback,
        (uint32_t)((uint64_t)e->time.tv_sec>>32),(uint32_t)e->time.tv_sec,
        (e->scenario==BAD_BOTH || e->scenario==CLOSE_FIRST || e->scenario==CLOSE_LAST)?1000000000u:(uint32_t)e->time.tv_nsec,
        6060606,0,0,(e->scenario==BAD_FLAGS || e->scenario==BAD_BOTH)?0x10u:
        WP_PRESENTATION_FEEDBACK_KIND_HW_CLOCK|WP_PRESENTATION_FEEDBACK_KIND_VSYNC);
    wl_resource_destroy(e->feedback);
    return 0;
}
static void schedule_result(struct fake *f, struct wl_client *c, struct timespec now) {
    struct later *e=calloc(1,sizeof(*e));
    if (!e) {wl_client_post_no_memory(c);return;}
    e->feedback=f->feedback;
    e->time=now;
    e->scenario=f->scenario;
    e->discarded=f->submitted==3 || f->scenario==ALL_DISCARD;
    e->destroyed.notify=result_gone;
    wl_resource_add_destroy_listener(e->feedback,&e->destroyed);
    f->feedback=NULL;
    if (f->scenario!=SLOW) {report_result(e);return;}
    e->timer=wl_event_loop_add_timer(wl_display_get_event_loop(f->display),report_result,e);
    /* Intentional early discard: completion can arrive out of submit order. */
    if (!e->timer || wl_event_source_timer_update(e->timer,e->discarded?1:55)<0)
        wl_client_post_implementation_error(c,"fixture cannot schedule feedback");
}
static void commit(struct wl_client *c,struct wl_resource *r) {
    struct fake *f=wl_resource_get_user_data(r);
    if (!f->configured) {
        struct wl_array states;wl_array_init(&states);
        xdg_toplevel_send_configure(f->top,320,180,&states);
        xdg_surface_send_configure(f->shell,wl_display_next_serial(f->display));
        wl_array_release(&states);f->configured=true;return;
    }
    if (!f->buffer) return;
    struct wl_shm_buffer *b=wl_shm_buffer_get(f->buffer);
    if (!b || wl_shm_buffer_get_width(b)!=320 || wl_shm_buffer_get_height(b)!=180
          || wl_shm_buffer_get_format(b)!=WL_SHM_FORMAT_XRGB8888) {
        wl_client_post_implementation_error(c,"unexpected synthetic buffer");return;
    }
    if (!f->entered) {
        if (f->scenario!=EMPTY && f->scenario!=OTHER) wl_surface_send_enter(r,f->output);
        if (f->scenario==OTHER || f->scenario==MULTI) wl_surface_send_enter(r,f->second);
        if (f->scenario==PLACEMENT_BATCH)
            wl_output_send_mode(f->output,WL_OUTPUT_MODE_CURRENT,1920,1080,165000);
        f->entered=true;
    }
    struct timespec delay={.tv_nsec=16*1000*1000};
    nanosleep(&delay,NULL);
    struct timespec now;
    if (clock_gettime(CLOCK_MONOTONIC,&now)<0) abort();
    if (f->cb && f->scenario!=FIRST_FRAME && !(f->scenario==PROGRESS && f->feedback)) {
        wl_callback_send_done(f->cb,(uint32_t)(now.tv_nsec/1000000));
        wl_resource_destroy(f->cb);f->cb=NULL;
    }
    if (f->feedback && f->scenario!=HANG) {
        f->submitted++;
        if (f->submitted==5 && f->scenario>=RESOLUTION && f->scenario<=INCOMPLETE) {
            if (f->scenario==SCALE) wl_output_send_scale(f->output,2);
            else if (f->scenario==RESOLUTION || f->scenario==INCOMPLETE)
                wl_output_send_mode(f->output,WL_OUTPUT_MODE_CURRENT,1920,1080,165000);
            else if (f->scenario==REFRESH)
                wl_output_send_mode(f->output,WL_OUTPUT_MODE_CURRENT,2560,1440,60000);
            else if (f->scenario==REPEAT || f->scenario==ATOMIC) {
                if (f->scenario==ATOMIC) {
                    wl_output_send_mode(f->output,WL_OUTPUT_MODE_CURRENT,1920,1080,60000);
                    wl_output_send_scale(f->output,2);
                }
                wl_output_send_mode(f->output,WL_OUTPUT_MODE_CURRENT,2560,1440,165000);
                wl_output_send_scale(f->output,1);
            }
            if (f->scenario!=INCOMPLETE) wl_output_send_done(f->output);
            puts("evento-objetivo");fflush(stdout);
        }
        /* Order is deterministic within one emitted Wayland event batch. */
        if (f->scenario==CLOSE_FIRST || f->scenario==CLOSE_ONLY)
            xdg_toplevel_send_close(f->top);
        if (f->scenario!=CLOSE_ONLY)
            schedule_result(f,c,now);
        if (f->scenario==CLOSE_LAST)
            xdg_toplevel_send_close(f->top);
    }
    wl_buffer_send_release(f->buffer);f->buffer=NULL;
}
static const struct wl_surface_interface surface={
    .destroy=destroy,.attach=attach,.frame=frame,.commit=commit,.damage_buffer=noop_box
};
static void create_surface(struct wl_client *c, struct wl_resource *r,uint32_t id) {
    struct wl_resource *s=wl_resource_create(c,&wl_surface_interface,4,id);
    if (!s) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(s,&surface,wl_resource_get_user_data(r),NULL);
}
static const struct wl_compositor_interface compositor={.create_surface=create_surface};
static void bind_compositor(struct wl_client *c,void *data,uint32_t version,uint32_t id) {
    struct wl_resource *r=wl_resource_create(c,&wl_compositor_interface,version,id);
    if (!r) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(r,&compositor,data,NULL);
}
static const struct wl_output_interface output={.release=destroy};
static void add_output(struct wl_client *c,void *data,uint32_t version,uint32_t id,bool is_second) {
    struct fake *f=data;
    struct wl_resource *r=wl_resource_create(c,&wl_output_interface,version,id);
    if (!r) {wl_client_post_no_memory(c);return;}
    if (is_second) f->second=r; else f->output=r;
    wl_resource_set_implementation(r,&output,data,NULL);
    wl_output_send_geometry(r,0,0,0,0,0,"","",WL_OUTPUT_TRANSFORM_NORMAL);
    wl_output_send_mode(r,WL_OUTPUT_MODE_CURRENT,2560,1440,165000);
    wl_output_send_scale(r,1);wl_output_send_name(r,is_second?"PRUEBA-2":"PRUEBA-1");
    wl_output_send_description(r,"Salida sintética");wl_output_send_done(r);
}
static void bind_output(struct wl_client *c,void *data,uint32_t version,uint32_t id) {
    add_output(c,data,version,id,false);
}
static void bind_second(struct wl_client *c,void *data,uint32_t version,uint32_t id) {
    add_output(c,data,version,id,true);
}
static const struct xdg_toplevel_interface top={
    .destroy=destroy,.set_title=noop_text,.set_app_id=noop_text,
    .set_min_size=noop_xy,.set_max_size=noop_xy
};
static void toplevel(struct wl_client *c, struct wl_resource *r,uint32_t id) {
    struct fake *f=wl_resource_get_user_data(r);
    f->top=wl_resource_create(c,&xdg_toplevel_interface,1,id);
    if (!f->top) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(f->top,&top,f,NULL);
}
static const struct xdg_surface_interface shell={
    .destroy=destroy,.get_toplevel=toplevel,.ack_configure=ack
};
static void get_shell(struct wl_client *c, struct wl_resource *r,uint32_t id,struct wl_resource *s) {
    (void)s;
    struct fake *f=wl_resource_get_user_data(r);
    f->shell=wl_resource_create(c,&xdg_surface_interface,1,id);
    if (!f->shell) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(f->shell,&shell,f,NULL);
}
static const struct xdg_wm_base_interface wm={.destroy=destroy,.get_xdg_surface=get_shell};
static void bind_wm(struct wl_client *c,void *data,uint32_t version,uint32_t id) {
    struct wl_resource *r=wl_resource_create(c,&xdg_wm_base_interface,version,id);
    if (!r) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(r,&wm,data,NULL);
}
static void feedback(struct wl_client *c,struct wl_resource *r,struct wl_resource *s,uint32_t id) {
    (void)s;
    struct fake *f=wl_resource_get_user_data(r);
    f->feedback=wl_resource_create(c,&wp_presentation_feedback_interface,wl_resource_get_version(r),id);
    if (!f->feedback) wl_client_post_no_memory(c);
}
static const struct wp_presentation_interface presentation={.destroy=destroy,.feedback=feedback};
static void bind_present(struct wl_client *c,void *data,uint32_t version,uint32_t id) {
    struct wl_resource *r=wl_resource_create(c,&wp_presentation_interface,version,id);
    if (!r) {wl_client_post_no_memory(c);return;}
    wl_resource_set_implementation(r,&presentation,data,NULL);
    wp_presentation_send_clock_id(r,CLOCK_MONOTONIC);
}
int main(int argc,char **argv) {
    if (argc>2) return 2;
    enum variant scenario=BASE;
    if (argc==2) {
        size_t i=0;
        for (;i<sizeof(names)/sizeof(names[0]);i++) if (!strcmp(argv[1],names[i])) break;
        if (i==sizeof(names)/sizeof(names[0])) return 2;
        scenario=(enum variant)i;
    }
    struct fake f={.display=wl_display_create(),.scenario=scenario};
    if (!f.display) return 2;
    if (!wl_global_create(f.display,&wl_compositor_interface,4,&f,bind_compositor)
        || !wl_global_create(f.display,&wl_output_interface,4,&f,bind_output)
        || ((scenario==OTHER || scenario==MULTI)
            && !wl_global_create(f.display,&wl_output_interface,4,&f,bind_second))
        || !wl_global_create(f.display,&xdg_wm_base_interface,1,&f,bind_wm)
        || !wl_global_create(f.display,&wp_presentation_interface,2,&f,bind_present)
        || wl_display_init_shm(f.display)<0 || wl_display_add_socket(f.display,"prueba-wayland")<0) return 2;
    puts("lista");fflush(stdout);
    wl_display_run(f.display);
    wl_display_destroy_clients(f.display);
    wl_display_destroy(f.display);
    return 0;
}
