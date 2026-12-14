#pragma once

#include <errno.h>
#include <float.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Format a whole record before touching the stream. One fwrite keeps concurrent
// producers from interleaving the prefix, message and final newline. Keep the
// common case allocation-free. Never emit a truncated CSV or binary header.
static inline bool macWriteRecord(FILE *file, const char *format, ...)
    __attribute__((format(printf, 2, 3)));
static inline bool macWriteRecord(FILE *file, const char *format, ...) {
    if (!file || !format) return false;
    char local[1024], *record = local;
    va_list args;
    va_start(args, format);
    const int len = vsnprintf(local, sizeof local, format, args);
    va_end(args);
    if (len < 0 || len > 65536) {
        if (file == stderr) fputs("[dm] renderer log record invalid or over 64 KiB\n", file);
        return false;
    }
    if ((size_t)len >= sizeof local) {
        record = malloc((size_t)len + 1);
        if (!record) return false;
        va_start(args, format);
        const int written = vsnprintf(record, (size_t)len + 1, format, args);
        va_end(args);
        if (written != len) { free(record); return false; }
    }
    bool ok = fwrite(record, 1, (size_t)len, file) == (size_t)len;
    if (record != local) free(record);
    return ok;
}

// Request files contain one unsigned decimal ID. Reject a partially read,
// oversized or malformed request instead of accidentally scheduling a capture.
static inline bool macReadToken(FILE *file, unsigned long long *token) {
    char text[64];
    size_t n = fread(text, 1, sizeof text, file);
    if (n == sizeof text || ferror(file) || !n || memchr(text, 0, n)) return false;
    text[n] = 0;
    const char *s = text + strspn(text, " \t\r\n");
    if (*s < '0' || *s > '9') return false;
    char *end;
    errno = 0;
    unsigned long long v = strtoull(s, &end, 10);
    if (errno || !v || end[strspn(end, " \t\r\n")]) return false;
    *token = v;
    return true;
}

// The persisted XV key is the first TSV field. The reason and frame fields
// are diagnostic text only. A long line must not turn into a second key.
static inline bool macReadXVTag(FILE *file, uint64_t *tag) {
    char line[256];
    while (fgets(line, sizeof line, file)) {
        size_t n = strcspn(line, "\t\r\n");
        bool valid = n && n <= 16 && n == strspn(line, "0123456789abcdefABCDEF");
        if (!strchr(line, '\n') && !feof(file)) {
            int ch;
            while ((ch = fgetc(file)) != EOF && ch != '\n') {}
        }
        if (!valid || ferror(file)) continue;
        line[n] = 0;
        *tag = strtoull(line, NULL, 16);
        return true;
    }
    return false;
}

static inline bool macShotSize(const char *s, int *width, int *height) {
    if (!s || *s < '0' || *s > '9') return false;
    char *end;
    errno = 0;
    unsigned long w = strtoul(s, &end, 10);
    if (errno || !w || w > 16384 || *end != 'x') return false;
    s = end + 1;
    if (*s < '0' || *s > '9') return false;
    unsigned long h = strtoul(s, &end, 10);
    // Diagnostic BGRA snapshots can allocate both a texture and a readback.
    if (errno || *end || !h || h > 16384 || w * h > 8192u * 4320u) return false;
    *width = (int)w;
    *height = (int)h;
    return true;
}

static inline bool macNormalized(const char *s, float *out, size_t count, char terminator) {
    if (!s || !count) return false;
    for (size_t i = 0; i < count; ++i) {
        char *end;
        errno = 0;
        double v = strtod(s, &end);
        if (end == s || errno || !isfinite(v) || v < 0 || v > 1 ||
            *end != (i + 1 == count ? terminator : ',')) return false;
        out[i] = (float)v;
        s = end + 1;
    }
    return true;
}

static inline bool macReadRegion(const char *s, float out[4]) {
    return macNormalized(s, out, 4, ':') && out[0] < out[2] && out[1] < out[3];
}

typedef struct { size_t x, y, width, height, bytes; } PJMacRegion;
static inline bool macRegionPixels(const float r[4], size_t width, size_t height, PJMacRegion *out) {
    if (!width || !height || width > 16384 || height > 16384) return false;
    // Check the order again after rounding. Sub-pixel spans can collapse.
    if (!(r[0] >= 0 && r[0] < r[2] && r[2] <= 1 &&
          r[1] >= 0 && r[1] < r[3] && r[3] <= 1)) return false;
    size_t x = (size_t)(r[0] * width), y = (size_t)(r[1] * height);
    size_t right = (size_t)(r[2] * width), bottom = (size_t)(r[3] * height);
    if (right <= x || bottom <= y) return false;
    size_t w = right - x, h = bottom - y;
    if (w * h > 8192u * 4320u) return false;
    *out = (PJMacRegion){x, y, w, h, w * h * 4};
    return true;
}

static inline bool macLinkStall(const char *s, double *at, double *duration) {
    if (!s) return false;
    char *end;
    errno = 0;
    double start = strtod(s, &end);
    if (errno || end == s || *end != ',' || !isfinite(start) || start <= 0) return false;
    s = end + 1;
    double span = strtod(s, &end);
    if (errno || end == s || *end || !isfinite(span) || span <= 0 || start > DBL_MAX - span)
        return false;
    *at = start;
    *duration = span;
    return true;
}
