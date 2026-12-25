// libc functions libical calls that ziex's wasm libc lacks: one "C" locale, no files.
#include <locale.h>

char *setlocale(int category, const char *locale) {
    return "C";
}

struct lconv *localeconv(void) {
    static struct lconv c = {.decimal_point = ".", .thousands_sep = "", .grouping = ""};
    return &c;
}

int access(const char *path, int mode) {
    return -1;
}
