#ifndef LCD_GATE_H
#define LCD_GATE_H
#include <stdbool.h>
#include <stdint.h>
enum lcd_state { LCD_WAIT, LCD_ADMIT, LCD_REJECT };
enum lcd_reason { LCD_NONE, LCD_CLOCK, LCD_EARLY, LCD_LATE, LCD_MISSING, LCD_DUPLICATE,
    LCD_BAD_PACKET, LCD_TARGET, LCD_MODE_EVENT, LCD_SYNC_DEADLINE, LCD_CONSUMED };
enum lcd_event { LCD_OBSERVE, LCD_EXACT_ACK, LCD_INVALID_ACK, LCD_DISCONTINUITY };
struct lcd_gate { uint64_t start,last,end,final; bool confirmed,used; enum lcd_reason first; };
static inline bool lcd_init(struct lcd_gate *g, uint64_t start) {
    const uint64_t confirm=UINT64_C(8000000000), final=UINT64_C(250000000);
    if(start>UINT64_MAX-confirm-final) return false;
    *g=(struct lcd_gate){.start=start,.last=start,.end=start+confirm,.final=start+confirm+final};
    return true;
}
static inline enum lcd_state lcd_fail(struct lcd_gate *g,enum lcd_reason why) {
    if(g->first==LCD_NONE) g->first=why;
    return LCD_REJECT;
}
/* Call on each callback and after dispatch. Only LCD_OBSERVE may release the gate.
   Caller must authenticate and drain packets and pass target_ok for actual membership. */
static inline enum lcd_state lcd_step(struct lcd_gate *g,uint64_t now,enum lcd_event ev,
                                      bool target_ok,bool mode_ready,bool synced,bool frame_pending) {
    if(g->first!=LCD_NONE) return LCD_REJECT;
    if(g->used) return lcd_fail(g,LCD_CONSUMED);
    if(now<g->start) return lcd_fail(g,ev==LCD_EXACT_ACK?LCD_EARLY:LCD_CLOCK);
    if(now<g->last) return lcd_fail(g,LCD_CLOCK);
    g->last=now;
    if(ev==LCD_INVALID_ACK) return lcd_fail(g,LCD_BAD_PACKET);
    if(ev==LCD_DISCONTINUITY && g->confirmed) return lcd_fail(g,LCD_MODE_EVENT);
    if(ev==LCD_EXACT_ACK) {
        if(g->confirmed) return lcd_fail(g,LCD_DUPLICATE);
        if(now>=g->end) return lcd_fail(g,LCD_LATE);
        if(!target_ok||!mode_ready) return lcd_fail(g,LCD_TARGET);
        g->confirmed=true;
        return LCD_WAIT;
    }
    if(g->confirmed&&(!target_ok||!mode_ready)) return lcd_fail(g,LCD_TARGET);
    if(now<g->end) return LCD_WAIT;
    if(!g->confirmed) return lcd_fail(g,LCD_MISSING);
    if(now>=g->final) return lcd_fail(g,LCD_SYNC_DEADLINE);
    if(ev!=LCD_OBSERVE||!synced||frame_pending) return LCD_WAIT;
    g->used=true;
    return LCD_ADMIT;
}
#endif
