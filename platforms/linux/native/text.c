#include "text/text.h"
#include <pango/pangocairo.h>
#include <pango/pangofc-fontmap.h>

// Keep packaged faces private to the application. Fontconfig still supplies
// normal system fallback for code points absent from the requested face.
static PangoFontMap *fonts;
static GHashTable *families;

void moi_text_clear(void) {
    g_clear_object(&fonts);
    g_clear_pointer(&families, g_hash_table_unref);
}

static const char *family_for(const char *file) {
    if (!fonts) {
        fonts = pango_cairo_font_map_new_for_font_type(CAIRO_FONT_TYPE_FT);
        FcConfig *config = FcInitLoadConfigAndFonts();
        if (!fonts || !config) {
            if (config) FcConfigDestroy(config);
            moi_text_clear();
            return NULL;
        }
        pango_fc_font_map_set_config(PANGO_FC_FONT_MAP(fonts), config);
        FcConfigDestroy(config);
        families = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, g_free);
    }
    if (!*file) return "sans-serif";
    const char *family = g_hash_table_lookup(families, file);
    if (family) return family;
    FcConfig *config = pango_fc_font_map_get_config(PANGO_FC_FONT_MAP(fonts));
    int count = 0;
    FcPattern *face = FcFreeTypeQuery((const FcChar8 *)file, 0, NULL, &count);
    if (!face) return NULL;
    FcChar8 *name = NULL;
    if (FcPatternGetString(face, FC_FAMILY, 0, &name) == FcResultMatch &&
        FcConfigAppFontAddFile(config, (const FcChar8 *)file)) {
        family = g_strdup((const char *)name);
        g_hash_table_insert(families, g_strdup(file), (void *)family);
        pango_fc_font_map_config_changed(PANGO_FC_FONT_MAP(fonts));
    }
    FcPatternDestroy(face);
    return family;
}

static bool shape(const char *text, const char *file, int px, int weight,
                  SDL_Surface **result, double *out, int units, int foreground) {
    if (!g_utf8_validate(text, -1, NULL)) return SDL_SetError("Invalid UTF-8 text");
    const char *family = family_for(file);
    if (!family) return SDL_SetError("Cannot load font: %s", file);
    PangoContext *context = pango_font_map_create_context(fonts);
    pango_context_set_round_glyph_positions(context, FALSE);
    PangoLayout *layout = pango_layout_new(context);
    g_object_unref(context);
    PangoFontDescription *font = pango_font_description_new();
    pango_font_description_set_family(font, family);
    pango_font_description_set_absolute_size(font, px * PANGO_SCALE);
    pango_font_description_set_weight(font, (PangoWeight)weight);
    pango_layout_set_font_description(layout, font);
    pango_font_description_free(font);
    pango_layout_set_text(layout, text, -1);
    int w, h, pad = 1 + px / 8;
    pango_layout_get_pixel_size(layout, &w, &h);
    w += 2 * pad;
    h += 2 * pad;
    bool ok = true;
    if (out) {
        out[0] = w;
        out[1] = h;
    }
    if (units >= 0) {
        // Pango indexes UTF-8 bytes. moi indexes UTF-16 units, including
        // both halves of a supplementary character at the same position.
        int i = 0;
        for (const char *p = text; *p; p = g_utf8_next_char(p)) {
            PangoRectangle pos;
            pango_layout_index_to_pos(layout, (int)(p - text), &pos);
            int length = g_utf8_get_char(p) > 0xffff ? 2 : 1;
            if (i + length > units) { ok = false; break; }
            for (int j = 0; j < length; ++j, ++i) {
                out[2*i+2] = pad + pos.x / (double)PANGO_SCALE;
                out[2*i+3] = pad + (pos.x + pos.width) / (double)PANGO_SCALE;
            }
        }
        ok = ok && i == units;
    }
    if (result) {
        if (w > 8192 || h > 4096 || w * h > 2097152) {
            ok = SDL_SetError("Text surface too large");
        } else {
            SDL_Surface *surface = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_ARGB8888);
            ok = surface != NULL;
            if (surface) {
                cairo_surface_t *mask = cairo_image_surface_create_for_data(surface->pixels,
                    CAIRO_FORMAT_ARGB32, w, h, surface->pitch);
                cairo_t *cr = cairo_create(mask);
                cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
                cairo_paint(cr);
                cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
                cairo_set_source_rgb(cr, ((foreground >> 16) & 255) / 255.0,
                                     ((foreground >> 8) & 255) / 255.0, (foreground & 255) / 255.0);
                cairo_move_to(cr, pad, pad);
                pango_cairo_show_layout(cr, layout);
                cairo_surface_flush(mask);
                ok = cairo_status(cr) == CAIRO_STATUS_SUCCESS;
                cairo_destroy(cr);
                cairo_surface_destroy(mask);
                if (ok) *result = surface;
                else SDL_DestroySurface(surface);
            }
        }
    }
    g_object_unref(layout);
    return ok;
}

bool moi_measure_text(const char *text, const char *file, int px, int weight, double *out) {
    return shape(text, file, px, weight, NULL, out, -1, 0xffffff);
}
bool moi_text_stops(const char *text, const char *file, int px, int units, double *out) {
    return shape(text, file, px, 400, NULL, out, units, 0xffffff);
}
SDL_Surface *moi_render_text(const char *text, const char *file, int px, int weight, int foreground) {
    SDL_Surface *result = NULL;
    shape(text, file, px, weight, &result, NULL, -1, foreground);
    return result;
}
