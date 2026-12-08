static bool pjdv_history_copy_view(const view_t *view) {
    return (!view->set_levels || (!view->base_level && view->nlevels <= 1)) &&
           (!view->set_layers || (!view->min_layer && view->nlayers <= 1)) &&
           (!view->set_format || view->format == NVN_FORMAT_RGBA8) &&
           (!view->set_target || view->target == NVN_TEXTURE_TARGET_2D) && !view->set_swizzle && !view->set_ds_mode;
}

static bool pjdv_history_surface(const tex_t *t) {
    return t->d.target == NVN_TEXTURE_TARGET_2D && t->d.format == NVN_FORMAT_RGBA8 &&
           t->d.width == 1280 && t->d.height == 720 && t->d.levels == 1 && t->d.samples <= 1 &&
           !t->has_layout && !(t->d.flags & (NVN_TEXTURE_FLAGS_LINEAR | NVN_TEXTURE_FLAGS_LINEAR_RENDER_TARGET |
                                            NVN_TEXTURE_FLAGS_VIDEO_DECODE | NVN_TEXTURE_FLAGS_SPARSE));
}

// Called only after resolving the copy's real source/destination textures.
// The first observed blend uses the game's own history. Learn its two copies
// before replacing a destination, and publish only after a full valid write.
static bool pjdv_copy_scene_history(const p_copy_t2t *c, id<MTLTexture> s, id<MTLTexture> d) {
    bool eligible = !c->flags && pjdv_history_full_region(c->sr) && pjdv_history_full_region(c->dr) &&
        (!c->has_sv || pjdv_history_copy_view(&c->sv)) && (!c->has_dv || pjdv_history_copy_view(&c->dv)) &&
        pjdv_history_surface(c->src) && pjdv_history_surface(c->dst) &&
        s.pixelFormat == MTLPixelFormatRGBA8Unorm && d.pixelFormat == s.pixelFormat;
    if (!pjdv_history_note_copy(&g_pjdv_scene_history, atomic_load(&g_cur_frame), g_pjdv_internal_height,
                                c->src->serial, c->dst->serial, eligible)) return false;
    if (!pjdv_is_promoted(c->src, s) || s.height != g_pjdv_internal_height ||
        d.width != 1280 || d.height != 720 || [d.label isEqual:PJDVNativeFramebuffer]) return false;
    MTLTextureDescriptor *desc = tex_desc(c->dst, 0);
    if (!desc) return false;
    desc.width = s.width;
    desc.height = s.height;
    desc.usage = d.usage;
    id<MTLTexture> target = [g_dev newTextureWithDescriptor:desc];
    if (!target) return false;
    BENC encoder = blit();
    if (!encoder) return false;
    res_add(target);
    enc_b_copy_texture(encoder, s, 0, 0, MTLOriginMake(0,0,0), MTLSizeMake(s.width,s.height,1),
                       target, 0, 0, MTLOriginMake(0,0,0));
    serial_put(c->dst->serial, target);
    MLOG("PJDV scene history src=%llu dst=%llu physical=%lux%lu", (unsigned long long)c->src->serial,
         (unsigned long long)c->dst->serial, (unsigned long)s.width, (unsigned long)s.height);
    return true;
}
