// A small cache of render descriptors that actually blocked a game submission.
#import <mach-o/loader.h>
#import <sys/file.h>

enum { PJDV_PRIORITY_PSO_LIMIT = 32 };
static const uint64_t PJDV_PRIORITY_PSO_NS = 16666667ull;
static NSString *g_priority_pso_path;
static dispatch_queue_t g_priority_pso_io;

static NSString *pjdv_renderer_build_uuid(void) {
    const struct mach_header *h = _dyld_get_image_header(0);
    if (!h || h->magic != MH_MAGIC_64) return nil;
    const uint8_t *p = (const uint8_t *)h + sizeof(struct mach_header_64), *end = p + h->sizeofcmds;
    for (uint32_t i = 0; i < h->ncmds && (size_t)(end - p) >= sizeof(struct load_command); i++) {
        const struct load_command *cmd = (const struct load_command *)p;
        if (cmd->cmdsize < sizeof(*cmd) || cmd->cmdsize > (size_t)(end - p)) break;
        if (cmd->cmd == LC_UUID && cmd->cmdsize >= sizeof(struct uuid_command))
            return [[NSUUID alloc] initWithUUIDBytes:((const struct uuid_command *)cmd)->uuid].UUIDString;
        p += cmd->cmdsize;
    }
    return nil;
}

static NSString *pjdv_priority_path(NSString *root, NSString *build, uint64_t device) {
    if (!root.length || !build.length || !device) return nil;
    return [root stringByAppendingPathComponent:[NSString stringWithFormat:@"PJDV/PipelineWarm/%s/%@-%llx/slow.tsv",
                                                 DMSH_CHAIN, build, (unsigned long long)device]];
}

static BOOL pjdv_priority_shader_name(const char name[24]) {
    if (strnlen(name, 24) != 18 || memcmp(name + 16, "_b", 2)) return NO;
    return strspn(name, "0123456789abcdef") == 16;
}

static BOOL pjdv_priority_key_valid(NSString *key) {
    pso_skey sk;
    if (pso_skey_parse(key.UTF8String, &sk) || sk.merged || sk.fz || sk.vs_stage != 0 || sk.fs_stage != 1 ||
        sk.k.vs || sk.k.fs || sk.k.fsfn || !pjdv_priority_shader_name(sk.vs) || !pjdv_priority_shader_name(sk.fs)) return NO;
    if (sk.k.samples != 1 && sk.k.samples != 2 && sk.k.samples != 4 && sk.k.samples != 8) return NO;
    for (int i = 0; i < 16; i++) if (sk.k.attr[i].stream >= 16) return NO;
    return YES;
}

static NSString *pjdv_priority_digest(NSString *key) {
    NSData *data = [key dataUsingEncoding:NSASCIIStringEncoding];
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, bytes);
    char hex[2 * CC_SHA256_DIGEST_LENGTH + 1];
    for (unsigned i = 0; i < sizeof bytes; i++) snprintf(hex + 2*i, 3, "%02x", bytes[i]);
    return @(hex);
}

// Keep keys in most-recent-first order. Ignore broken rows and limit reads before decoding.
static NSArray<NSString *> *pjdv_priority_read(NSString *path) {
    struct stat st;
    const size_t row = CC_SHA256_DIGEST_LENGTH * 2 + 1 + sizeof(pso_skey) * 2 + 1;
    if (!path || stat(path.fileSystemRepresentation, &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 ||
        st.st_size > PJDV_PRIORITY_PSO_LIMIT * row) return @[];
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSASCIIStringEncoding error:nil];
    NSMutableOrderedSet<NSString *> *keys = [NSMutableOrderedSet orderedSet];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *parts = [line componentsSeparatedByString:@"\t"];
        if (parts.count == 2 && [parts[0] isEqual:pjdv_priority_digest(parts[1])] && pjdv_priority_key_valid(parts[1]))
            [keys addObject:parts[1]];
    }
    return keys.array;
}

static BOOL pjdv_priority_store(NSString *path, NSString *key) {
    if (!path || !pjdv_priority_key_valid(key)) return NO;
    if (![NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                                                   attributes:nil error:nil]) return NO;
    int fd = open([path stringByAppendingString:@".lock"].fileSystemRepresentation, O_CREAT | O_RDWR, 0600);
    if (fd < 0) return NO;
    if (flock(fd, LOCK_EX)) { close(fd); return NO; }
    NSMutableArray<NSString *> *keys = [pjdv_priority_read(path) mutableCopy];
    [keys removeObject:key];
    [keys insertObject:key atIndex:0];
    if (keys.count > PJDV_PRIORITY_PSO_LIMIT) [keys removeLastObject];
    NSMutableString *text = [NSMutableString string];
    for (NSString *k in keys) [text appendFormat:@"%@\t%@\n", pjdv_priority_digest(k), k];
    NSData *bytes = [text dataUsingEncoding:NSASCIIStringEncoding];
    char *temporary = strdup([path stringByAppendingString:@".new.XXXXXX"].fileSystemRepresentation);
    int out = temporary ? mkstemp(temporary) : -1;
    size_t written = 0;
    while (out >= 0 && written < bytes.length) {
        ssize_t n = write(out, (const uint8_t *)bytes.bytes + written, bytes.length - written);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        written += (size_t)n;
    }
    BOOL success = NO;
    if (out >= 0) {
        int closed = close(out);
        success = !closed && written == bytes.length && !rename(temporary, path.fileSystemRepresentation);
        if (!success) unlink(temporary);
    }
    free(temporary);
    close(fd);
    return success;
}

static void pjdv_priority_configure(void) {
    if (getenv("DM_PSO_MANIFEST") || getenv("DM_PSO_USER") || getenv("DM_NVN_HILITE") || getenv("PJDV_EYE_PROBE")) return;
    const char *testRoot = getenv("PJDV_APP_DATA_TEST_ROOT");
    NSString *root = testRoot && testRoot[0] == '/' ? [@(testRoot) stringByAppendingPathComponent:@"Caches"] :
                     NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    g_priority_pso_path = pjdv_priority_path(root, pjdv_renderer_build_uuid(), g_dev.registryID);
    if (g_priority_pso_path) g_priority_pso_io = dispatch_queue_create("pjdv.pipeline-warm.persist", DISPATCH_QUEUE_SERIAL);
}

static void pjdv_priority_note(const char *hex, uint64_t blocked, uint64_t frame, const pso_skey *sk) {
    if (!g_priority_pso_io || blocked < PJDV_PRIORITY_PSO_NS || sk->merged || sk->fz) return;
    NSString *key = @(hex), *vs = @(sk->vs), *fs = @(sk->fs);
    dispatch_async(g_priority_pso_io, ^{
        BOOL stored = pjdv_priority_store(g_priority_pso_path, key);
        MLOG("PJDV slow PSO frame=%llu submit_ms=%.2f vs=%s fs=%s sha256=%s saved=%d",
             (unsigned long long)frame, blocked/1e6, vs.UTF8String, fs.UTF8String, pjdv_priority_digest(key).UTF8String, stored);
    });
}
