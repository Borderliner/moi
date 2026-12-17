#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <dwrite_3.h>
#include <d2d1.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <memory>
#include <new>
#include "text/text.h"

using Microsoft::WRL::ComPtr;

namespace {
struct Apartment {
    HRESULT status = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    ~Apartment() { if (SUCCEEDED(status)) CoUninitialize(); }
};

// A list can introduce several new labels per frame. Building the same
// font collection for every string is much more expensive than shaping it.
struct AssetFont {
    char *file = nullptr;
    WCHAR family[256] = {};
    ComPtr<IDWriteFontCollection1> collection;
    ~AssetFont() { SDL_free(file); }
};

// Each uncached string needs its own layout and mask, but creating and
// destroying the factories for every label defeats the shared font cache.
// Keep the COM apartment alive until its last interface is released.
struct TextContext {
    Apartment com;
    ComPtr<IDWriteFactory> write;
    ComPtr<IWICImagingFactory> wic;
    ComPtr<ID2D1Factory> d2d;
    ComPtr<IDWriteRenderingParams1> params;
    AssetFont fonts[8];
    unsigned next = 0;
};

thread_local std::unique_ptr<TextContext> context;

struct Wide {
    WCHAR *value;
    explicit Wide(const char *s)
        : value((WCHAR *)SDL_iconv_string("UTF-16LE", "UTF-8", s, SDL_strlen(s)+1)) {}
    ~Wide() { SDL_free(value); }
};

#define CHECK(expr) do { HRESULT hr_ = (expr); if (FAILED(hr_)) return hr_; } while (0)

HRESULT shape(const char *utf8, const char *file, int size, int weight, SDL_Surface **result,
              int units, double *stops, double *dimensions = nullptr, int foreground = 0xffffff) {
    if (!context) {
        std::unique_ptr<TextContext> next(new (std::nothrow) TextContext());
        if (!next) return E_OUTOFMEMORY;
        if (FAILED(next->com.status) && next->com.status != RPC_E_CHANGED_MODE) return next->com.status;
        CHECK(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory),
                                  reinterpret_cast<IUnknown **>(next->write.GetAddressOf())));
        context = std::move(next);
    }
    Wide text(utf8);
    if (!text.value) return E_OUTOFMEMORY;
    auto &write = context->write;
    AssetFont *asset = nullptr;
    if (*file) {
        for (auto &entry : context->fonts) {
            if (entry.file && SDL_strcmp(entry.file, file) == 0) {
                asset = &entry;
                break;
            }
        }
    }
    if (*file && !asset) {
        Wide path(file);
        if (!path.value) return E_OUTOFMEMORY;
        ComPtr<IDWriteFactory5> factory;
        ComPtr<IDWriteFontFile> font;
        ComPtr<IDWriteFontSetBuilder1> builder;
        ComPtr<IDWriteFontSet> set;
        ComPtr<IDWriteFontFamily> first;
        ComPtr<IDWriteLocalizedStrings> names;
        ComPtr<IDWriteFontCollection1> fonts;
        CHECK(write.As(&factory));
        CHECK(write->CreateFontFileReference(path.value, nullptr, &font));
        CHECK(factory->CreateFontSetBuilder(&builder));
        CHECK(builder->AddFontFile(font.Get()));
        CHECK(builder->CreateFontSet(&set));
        CHECK(factory->CreateFontCollectionFromFontSet(set.Get(), &fonts));
        CHECK(fonts->GetFontFamily(0, &first));
        CHECK(first->GetFamilyNames(&names));
        asset = &context->fonts[context->next++ % ARRAYSIZE(context->fonts)];
        SDL_free(asset->file);
        asset->file = nullptr;
        CHECK(names->GetString(0, asset->family, ARRAYSIZE(asset->family)));
        asset->collection = std::move(fonts);
        asset->file = SDL_strdup(file);
    }

    ComPtr<IDWriteTextFormat> format;
    ComPtr<IDWriteTextLayout> layout;
    CHECK(write->CreateTextFormat(asset ? asset->family : L"Segoe UI",
          asset ? asset->collection.Get() : nullptr, static_cast<DWRITE_FONT_WEIGHT>(weight),
          DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, (float)size, L"", &format));
    CHECK(format->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP));
    // Resolve the paragraph's base direction from its first strong character.
    for (const WCHAR *p = text.value; *p; ++p) {
        WORD type;
        if (!GetStringTypeW(CT_CTYPE2, p, 1, &type)) break;
        if (type == C2_LEFTTORIGHT) break;
        if (type == C2_RIGHTTOLEFT) {
            CHECK(format->SetReadingDirection(DWRITE_READING_DIRECTION_RIGHT_TO_LEFT));
            CHECK(format->SetTextAlignment(DWRITE_TEXT_ALIGNMENT_TRAILING));
            break;
        }
    }
    CHECK(write->CreateTextLayout(text.value, (UINT32)lstrlenW(text.value),
                                  format.Get(), 8192, 4096, &layout));
    DWRITE_TEXT_METRICS m;
    CHECK(layout->GetMetrics(&m));
    int pad = 1 + size / 8;
    if (stops) {
        if (units != lstrlenW(text.value)) return E_INVALIDARG;
        stops[0] = SDL_ceilf(m.widthIncludingTrailingWhitespace) + 2*pad;
        stops[1] = SDL_ceilf(m.height) + 2*pad;
        for (int i = 0; i < units; ++i) {
            float x, y;
            DWRITE_HIT_TEST_METRICS hit;
            CHECK(layout->HitTestTextPosition(i, FALSE, &x, &y, &hit));
            stops[2*i+2] = x + pad;
            CHECK(layout->HitTestTextPosition(i, TRUE, &x, &y, &hit));
            stops[2*i+3] = x + pad;
        }
        return S_OK;
    }
    // Fitting a long label needs its metrics, never a bitmap of that size.
    if (dimensions) {
        dimensions[0] = SDL_ceilf(m.widthIncludingTrailingWhitespace) + 2*pad;
        dimensions[1] = SDL_ceilf(m.height) + 2*pad;
        return S_OK;
    }
    if (m.widthIncludingTrailingWhitespace > 8192 || m.height > 4096) return E_INVALIDARG;
    int w = (int)SDL_ceilf(m.widthIncludingTrailingWhitespace) + 2*pad;
    int h = (int)SDL_ceilf(m.height) + 2*pad;
    if (w*h > 2097152) return E_INVALIDARG;

    auto &wic = context->wic;
    auto &d2d = context->d2d;
    ComPtr<IWICBitmap> bitmap;
    ComPtr<ID2D1RenderTarget> target;
    ComPtr<ID2D1SolidColorBrush> brush;
    if (!wic) CHECK(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&wic)));
    CHECK(wic->CreateBitmap(w, h, GUID_WICPixelFormat32bppPBGRA, WICBitmapCacheOnLoad, &bitmap));
    if (!d2d) CHECK(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, d2d.GetAddressOf()));
    CHECK(d2d->CreateWicBitmapRenderTarget(bitmap.Get(), D2D1::RenderTargetProperties(
          D2D1_RENDER_TARGET_TYPE_SOFTWARE, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM,
          D2D1_ALPHA_MODE_PREMULTIPLIED), 96, 96), &target));
    CHECK(target->CreateSolidColorBrush(D2D1::ColorF(static_cast<UINT32>(foreground)), &brush));
    target->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    // Screen-specific contrast boosts thicken both edges.
    ComPtr<IDWriteFactory1> rendering;
    auto &params = context->params;
    if (!params && SUCCEEDED(write.As(&rendering))) {
        rendering->CreateCustomRenderingParams(
            1.f, 0.f, 0.f, 0.f, DWRITE_PIXEL_GEOMETRY_FLAT,
            DWRITE_RENDERING_MODE_DEFAULT, &params);
    }
    if (params) target->SetTextRenderingParams(params.Get());
    target->BeginDraw();
    target->Clear(D2D1::ColorF(0.f, 0.f, 0.f, 0.f));
    target->DrawTextLayout(D2D1::Point2F((float)pad, (float)pad), layout.Get(), brush.Get(),
                           D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT);
    CHECK(target->EndDraw());
    *result = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_ARGB8888);
    if (!*result) return E_OUTOFMEMORY;
    return bitmap->CopyPixels(nullptr, (*result)->pitch, (*result)->pitch*h, (BYTE *)(*result)->pixels);
}
} // namespace

void moi_text_clear(void) { context.reset(); }

bool moi_measure_text(const char *utf8, const char *file, int pixels, int weight, double *out) {
    HRESULT hr = shape(utf8, file, pixels, weight, nullptr, 0, nullptr, out);
    if (FAILED(hr)) SDL_SetError("DirectWrite measurement failed (0x%08lx)", (unsigned long)hr);
    return SUCCEEDED(hr);
}

bool moi_text_stops(const char *utf8, const char *file, int pixels, int units, double *out) {
    return SUCCEEDED(shape(utf8, file, pixels, DWRITE_FONT_WEIGHT_NORMAL, nullptr, units, out));
}

SDL_Surface *moi_render_text(const char *utf8, const char *file, int pixels, int weight, int foreground) {
    SDL_Surface *surface = nullptr;
    HRESULT hr = shape(utf8, file, pixels, weight, &surface, 0, nullptr, nullptr, foreground);
    if (FAILED(hr)) {
        SDL_DestroySurface(surface);
        SDL_SetError("DirectWrite text rendering failed (0x%08lx)", (unsigned long)hr);
        return nullptr;
    }
    return surface;
}
