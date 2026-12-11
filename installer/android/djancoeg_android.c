// Djancoeg Tournament - Android glue between raylib's NativeActivity entry and the .NET game.
// Dibuat oleh Ariana Mischa Fadhila dari Syubadubin Studios.
//
// raylib's android_main() (rcore_android.c) runs on the native-app-glue thread and calls main().
// The .NET activity registers its managed entry point with djancoeg_set_main() before the native
// activity starts; main() waits briefly for it in case the glue thread wins the race.
#include <stddef.h>
#include <time.h>
#include <android/log.h>
#include <GLES3/gl3.h>

// rlgl's ES3 path still calls the EXT entry point for multiple render targets; ES 3.0 has it in core.
__attribute__((visibility("default"))) void glDrawBuffersEXT(GLsizei n, const GLenum *bufs) { glDrawBuffers(n, bufs); }

typedef int (*djancoeg_main_fn)(void);

static volatile djancoeg_main_fn g_main = NULL;

__attribute__((visibility("default"))) void djancoeg_set_main(djancoeg_main_fn fn)
{
    __atomic_store_n(&g_main, fn, __ATOMIC_SEQ_CST);
}

int main(int argc, char *argv[])
{
    (void)argc; (void)argv;
    struct timespec wait = { 0, 10 * 1000 * 1000 };
    for (int i = 0; i < 500; i++)
    {
        djancoeg_main_fn fn = __atomic_load_n(&g_main, __ATOMIC_SEQ_CST);
        if (fn != NULL) return fn();
        nanosleep(&wait, NULL);
    }
    __android_log_print(ANDROID_LOG_ERROR, "Djancoeg", "managed entry point was never registered");
    return 1;
}
