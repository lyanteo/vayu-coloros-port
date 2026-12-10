/* Initializer probe only. No guessed detector/template API is invoked. */
#include <dlfcn.h>
#include <stdio.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    alarm(40);
    void *library = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!library) {
        fprintf(stderr, "loader: %s\n", dlerror());
        return 3;
    }
    int (*create)(void) = (int (*)(void))dlsym(library, "sec_face_create");
    void (*destroy)(void) = (void (*)(void))dlsym(library, "sec_face_destroy");
    if (!create || !destroy) {
        fprintf(stderr, "required initializer symbol unavailable\n");
        dlclose(library);
        return 4;
    }
    const int result = create();
    if (result == 0) destroy();
    printf("{\"createReturn\":%d,\"destroyCalled\":%s}\n", result, result == 0 ? "true" : "false");
    dlclose(library);
    return result == 0 ? 0 : 5;
}
