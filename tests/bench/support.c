#include <stdarg.h>
#include "util.h"

void setStats(int enable) { MMIO_STATS = enable; }

static void puts_raw(const char *s) { while (*s) MMIO_PUTC = *s++; }

static void put_int(long v)
{
    char buf[12], *p = buf + sizeof buf;
    unsigned long u = v < 0 ? -(unsigned long)v : (unsigned long)v;
    *--p = 0;
    do *--p = '0' + u % 10; while (u /= 10);
    if (v < 0) *--p = '-';
    puts_raw(p);
}

static void vprint(const char *f, va_list ap)
{
    for (; *f; f++) {
        if (*f != '%') { MMIO_PUTC = *f; continue; }
        if (*++f == 'l') f++;
        switch (*f) {
            case 'd': put_int(va_arg(ap, long)); break;
            case 'c': MMIO_PUTC = va_arg(ap, int); break;
            case 's': puts_raw(va_arg(ap, const char *)); break;
            default:  MMIO_PUTC = *f;
        }
    }
}

int printf(const char *fmt, ...)
{
    va_list ap; va_start(ap, fmt); vprint(fmt, ap); va_end(ap);
    return 0;
}

// Dhrystone mencetak nilai akhirnya lewat debug_printf yang dikosongkan. Dengan
// -Wl,--wrap nilai itu dicetak, sehingga run.sh bisa memeriksa hasilnya.
void __wrap_debug_printf(const char *fmt, ...)
{
    va_list ap; va_start(ap, fmt); vprint(fmt, ap); va_end(ap);
}
