// Read-only view of the resolved song parameter file for experimental internal rendering.
// Disk format: three LE64 header fields followed by fixed 32-byte cue records.
#include <math.h>
#include <strings.h>

typedef struct {
    int64_t size;
    size_t insertion;
    size_t growth;
    uint64_t header[3];
    uint32_t cue[8];
} pjdv_adp_view;

enum { PJDV_ADP_LIMIT = 512 * 1024, PJDV_ADP_FDS = sizeof g_fmode };
static _Atomic(pjdv_adp_view *) pjdv_adp_handles[PJDV_ADP_FDS];
static pthread_mutex_t pjdv_adp_lock = PTHREAD_MUTEX_INITIALIZER;

static int pjdv_adp_property(const char *path) {
    const char *slash = strrchr(path, '/');
    static const char folder[] = "/add_param";
    if (!slash || (size_t)(slash - path) < sizeof folder - 1 ||
        strncasecmp(slash - (sizeof folder - 1), folder, sizeof folder - 1) ||
        strncasecmp(slash + 1, "pv_", 3)) return 0;
    const char *digits = slash + 4, *s = digits;
    while (*s >= '0' && *s <= '9') s++;
    if (s == digits || strcasecmp(s, ".adp")) return 0;
    const char *height = getenv("PJDV_INTERNAL_HEIGHT");
    // Fixed 720p needs the full 1280x720 viewport even though its render
    // attachments already have the requested size. Keep authored curves below.
    if (!height || (strcmp(height,"720") && strcmp(height,"1080"))) return 0;
    // hle_oe returns handheld operation mode for native Touch Play in both performance modes.
    return 77;
}

// Only a stock, single, time-zero handheld scale on the known sixteenth-step ladder is upgraded.
// A Mod's own setting and animated or alternate-track curves always take precedence.
// All unrelated records, including unknown properties and padding, pass through unchanged.
static int pjdv_adp_inspect(int fd, int64_t size, uint32_t property, int stock, pjdv_adp_view *view) {
    const size_t header = sizeof view->header, stride = sizeof view->cue;
    if (size < (int64_t)(header + stride) || size > PJDV_ADP_LIMIT ||
        ((size_t)size - header) % stride) return 0;
    uint64_t fields[3];
    if (pread(fd,fields,header,0) != (ssize_t)header || fields[2] != header ||
        fields[1] != (size_t)size - header || fields[0] != fields[1] / stride) return 0;
    uint32_t (*rows)[8] = malloc((size_t)fields[1]);
    if (!rows) return 0;
    size_t got = 0;
    while (got < fields[1]) {
        ssize_t n = pread(fd,(char *)rows + got,(size_t)fields[1] - got,(off_t)(header + got));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        got += (size_t)n;
    }
    int valid = got == fields[1];
    size_t initial = 0, static_row = SIZE_MAX;
    for (size_t i = 0; valid && i < fields[0]; i++) {
        const uint32_t *row = rows[i];
        float seconds;
        memcpy(&seconds,row,sizeof seconds);
        // Only the low byte of the alternate-PV field is defined. Some stock files
        // have nonzero padding, which we keep verbatim as part of their record.
        unsigned alternate = row[4] & 0xff;
        valid = isfinite(seconds) && seconds >= 0 && (int32_t)row[2] >= 0 && alternate <= 1;
        int opening = seconds == 0 && row[2] == 0 && !alternate && initial == i;
        if (row[5] == property) {
            float scale;
            memcpy(&scale, &row[6], sizeof scale);
            valid = valid && stock && static_row == SIZE_MAX && opening &&
                    scale >= .625f && scale <= .875f && scale * 16 == floorf(scale * 16);
            static_row = i;
        }
        if (opening) initial++;
    }
    if (valid && initial) {
        size_t growth = static_row == SIZE_MAX ? stride : 0;
        *view = (pjdv_adp_view){ .size = size + (int64_t)growth, .growth = growth,
                                 .insertion = header + (growth ? initial : static_row) * stride,
                                 .header = {fields[0] + (growth != 0), fields[1] + growth, header} };
        memcpy(view->cue,rows[growth ? 0 : static_row],stride);
        view->cue[5] = property;
        view->cue[6] = 0x3f800000; // float 1.0
    }
    free(rows);
    return valid && initial;
}

static int pjdv_adp_sparse(const char *path) {
    char sidecar[PATH_MAX];
    int count = snprintf(sidecar, sizeof sidecar, "%s.holes", path);
    return count < 0 || (size_t)count >= sizeof sidecar || !access(sidecar, F_OK);
}

static void pjdv_adp_opened(int fd, const char *path, int64_t size, int stock) {
    if ((unsigned)fd >= PJDV_ADP_FDS) return;
    int property = pjdv_adp_property(path);
    pjdv_adp_view view;
    if (!property || pjdv_adp_sparse(path) || !pjdv_adp_inspect(fd,size,(uint32_t)property,stock,&view)) return;
    pjdv_adp_view *owned = malloc(sizeof *owned);
    if (owned) {
        *owned = view;
        atomic_store(&pjdv_adp_handles[fd],owned);
    }
}

static int pjdv_adp_get(int fd, pjdv_adp_view *view) {
    if ((unsigned)fd >= PJDV_ADP_FDS || !atomic_load(&pjdv_adp_handles[fd])) return 0;
    pthread_mutex_lock(&pjdv_adp_lock);
    pjdv_adp_view *owned = atomic_load(&pjdv_adp_handles[fd]);
    int active = owned != NULL;
    if (active) *view = *owned;
    pthread_mutex_unlock(&pjdv_adp_lock);
    return active;
}

static void pjdv_adp_closed(int fd) {
    if ((unsigned)fd >= PJDV_ADP_FDS || !atomic_load(&pjdv_adp_handles[fd])) return;
    pthread_mutex_lock(&pjdv_adp_lock);
    free(atomic_exchange(&pjdv_adp_handles[fd],NULL));
    pthread_mutex_unlock(&pjdv_adp_lock);
}

// A view holds the header and one cue per active handle. Original cue payloads are read directly
// from the selected fd. No shared file offsets, temporary copies or scans at startup.
static ssize_t pjdv_adp_read(const pjdv_adp_view *v, int fd, void *buf, size_t n, int64_t off) {
    if (off < 0) { errno = EINVAL; return -1; }
    if (off >= v->size) return 0;
    if (n > (size_t)(v->size - off)) n = (size_t)(v->size - off);
    size_t done = 0;
    while (done < n) {
        size_t pos = (size_t)off + done, next;
        const uint8_t *bytes = NULL;
        int64_t physical = (int64_t)pos;
        if (pos < sizeof v->header) {
            bytes = (const uint8_t *)v->header + pos; next = sizeof v->header;
        } else if (pos < v->insertion) {
            next = v->insertion;
        } else if (pos < v->insertion + sizeof v->cue) {
            bytes = (const uint8_t *)v->cue + (pos - v->insertion); next = v->insertion + sizeof v->cue;
        } else {
            physical -= (int64_t)v->growth; next = (size_t)v->size;
        }
        size_t count = next - pos;
        if (count > n - done) count = n - done;
        if (bytes) memcpy((uint8_t *)buf + done,bytes,count);
        else {
            ssize_t readBytes = pread(fd,(uint8_t *)buf + done,count,physical);
            if (readBytes < 0 && errno == EINTR) continue;
            if (readBytes <= 0) return done ? (ssize_t)done : readBytes;
            count = (size_t)readBytes;
        }
        done += count;
    }
    return (ssize_t)done;
}

// Directory listing and open use the same resolver. Writable mounts and sparse archives
// retain their original metadata and contents.
static int64_t pjdv_adp_directory_size(const char *path, int64_t size, int ro, int stock) {
    int property = ro ? pjdv_adp_property(path) : 0;
    if (!property || size < 56 || size > PJDV_ADP_LIMIT || pjdv_adp_sparse(path)) return size;
    int fd = open(path,O_RDONLY);
    if (fd < 0) return size;
    pjdv_adp_view view;
    int match = pjdv_adp_inspect(fd,size,(uint32_t)property,stock,&view);
    close(fd);
    return match ? view.size : size;
}
