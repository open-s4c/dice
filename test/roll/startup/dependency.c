/* Trigger an intercepted call before the runtime's constructors run. */
#include <pthread.h>
#include <stdlib.h>

static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;

void
startup_trigger(void)
{
    if (pthread_mutex_lock(&mutex) != 0 || pthread_mutex_unlock(&mutex) != 0)
        abort();
}

static void __attribute__((constructor))
startup_ctor(void)
{
    startup_trigger();
}
