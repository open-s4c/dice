#include <dice/roll.h>
#include <stdio.h>
#include <stdlib.h>

void startup_trigger(void);

static unsigned init_count;
static unsigned lock_count;
static unsigned uninitialized_locks;

static enum ps_err
observe(chain_id chain, type_id type, void *event, struct metadata *md)
{
    (void)chain;
    (void)event;
    if (self_id(md) == MAIN_THREAD) {
        if (type == EVENT_SELF_INIT)
            init_count++;
        else if (type == EVENT_MUTEX_LOCK) {
            lock_count++;
            if (init_count != 1)
                uninitialized_locks++;
        }
    }
    return PS_OK;
}

/* Register dynamically, like a subscriber in dice-rs. */
static void __attribute__((constructor))
register_observer(void)
{
    const int slot = DICE_LAST_KNOWN_SLOT + 1;
    if (ps_subscribe(CHAIN_CAPTURE_EVENT, EVENT_SELF_INIT, observe, slot) != PS_OK ||
        ps_subscribe(CHAIN_CAPTURE_BEFORE, EVENT_MUTEX_LOCK, observe, slot) != PS_OK)
        abort();
}

int
startup_check(void)
{
    unsigned before = lock_count;
    startup_trigger();

    if (lock_count != before + 1) {
        fprintf(stderr, "test did not capture the main-thread mutex lock\n");
        return EXIT_FAILURE;
    }
    if (init_count != 1 || uninitialized_locks != 0) {
        fprintf(stderr, "expected one SELF_INIT before capture, got %u "
                        "init events and %u uninitialized locks\n",
                init_count, uninitialized_locks);
        return EXIT_FAILURE;
    }
    return EXIT_SUCCESS;
}
