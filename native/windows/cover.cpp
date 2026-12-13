#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <winrt/base.h>
#include <algorithm>
#include <vector>
#include "../playback.h"

using winrt::check_hresult;
using winrt::com_ptr;

namespace {
// The Windows thumbnail provider can miss APIC frames in ID3v2.4 tags.
// Bound reads to the tag, skip unrelated frames and pass image decoding to WIC.
unsigned syncsafe(const BYTE *p) {
    return (p[0] << 21) | (p[1] << 14) | (p[2] << 7) | p[3];
}

bool picture(const char *path, std::vector<BYTE>& image) {
    std::unique_ptr<SDL_IOStream, decltype(&SDL_CloseIO)> file(SDL_IOFromFile(path, "rb"), SDL_CloseIO);
    BYTE header[10];
    auto read = [&](void *data, size_t n) { return SDL_ReadIO(file.get(), data, n) == n; };
    if (!file || !read(header, 10) || memcmp(header, "ID3", 3) || header[3] != 4 ||
        (header[5] & 0x80)) return false;
    unsigned remaining = syncsafe(header + 6);
    if (remaining > 16 * 1024 * 1024) return false;
    if (header[5] & 0x40) {
        if (remaining < 4 || !read(header, 4)) return false;
        unsigned ext = syncsafe(header);
        if (ext < 4 || ext > remaining || SDL_SeekIO(file.get(), ext - 4, SDL_IO_SEEK_CUR) < 0) return false;
        remaining -= ext;
    }
    while (remaining >= 10 && read(header, 10) && header[0]) {
        unsigned n = syncsafe(header + 4);
        if (!n || n > remaining - 10) break;
        remaining -= n + 10;
        if (memcmp(header, "APIC", 4) || header[9] != 0) {
            if (SDL_SeekIO(file.get(), n, SDL_IO_SEEK_CUR) < 0) return false;
            continue;
        }
        image.resize(n);
        if (!read(image.data(), n) || n < 6) return false;
        size_t i = 1;
        while (i < n && image[i]) ++i; // MIME type
        if (i + 2 >= n) return false;
        i += 2; // NUL and picture type
        int unit = image[0] == 1 || image[0] == 2 ? 2 : 1;
        while (i + unit <= n && (image[i] || (unit == 2 && image[i+1]))) i += unit;
        i += unit;
        if (i >= n) return false;
        image.erase(image.begin(), image.begin() + i);
        return true;
    }
    return false;
}

void render(IWICImagingFactory *factory, IWICBitmapSource *source, int side, BYTE *out) {
    UINT w, h;
    check_hresult(source->GetSize(&w, &h));
    if (!w || !h || w > 16384 || h > 16384 || w > 32000000 / h) throw winrt::hresult_invalid_argument();
    int edge = static_cast<int>(std::min(w, h));
    WICRect rect = {(static_cast<int>(w)-edge)/2, (static_cast<int>(h)-edge)/2, edge, edge};
    com_ptr<IWICBitmapClipper> clip;
    check_hresult(factory->CreateBitmapClipper(clip.put()));
    check_hresult(clip->Initialize(source, &rect));
    com_ptr<IWICBitmapScaler> scale;
    check_hresult(factory->CreateBitmapScaler(scale.put()));
    check_hresult(scale->Initialize(clip.get(), side, side, WICBitmapInterpolationModeFant));
    com_ptr<IWICFormatConverter> convert;
    check_hresult(factory->CreateFormatConverter(convert.put()));
    check_hresult(convert->Initialize(scale.get(), GUID_WICPixelFormat32bppRGBA,
        WICBitmapDitherTypeNone, nullptr, 0, WICBitmapPaletteTypeCustom));
    check_hresult(convert->CopyPixels(nullptr, side * 4, side * side * 4, out));
}

bool load(const char *path, int side, BYTE *out) {
    auto wide = winrt::to_hstring(path);
    com_ptr<IWICImagingFactory> factory;
    check_hresult(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(factory.put())));
    com_ptr<IShellItemImageFactory> item;
    check_hresult(SHCreateItemFromParsingName(wide.c_str(), nullptr, IID_PPV_ARGS(item.put())));
    HBITMAP handle = nullptr;
    if (SUCCEEDED(item->GetImage({side, side}, SIIGBF_THUMBNAILONLY | SIIGBF_BIGGERSIZEOK, &handle)) && handle) {
        com_ptr<IWICBitmap> bitmap;
        HRESULT hr = factory->CreateBitmapFromHBITMAP(handle, nullptr, WICBitmapIgnoreAlpha, bitmap.put());
        DeleteObject(handle);
        check_hresult(hr);
        render(factory.get(), bitmap.get(), side, out);
        return true;
    }
    std::vector<BYTE> bytes;
    if (!picture(path, bytes)) return false;
    com_ptr<IWICStream> stream;
    check_hresult(factory->CreateStream(stream.put()));
    check_hresult(stream->InitializeFromMemory(bytes.data(), static_cast<DWORD>(bytes.size())));
    com_ptr<IWICBitmapDecoder> decoder;
    check_hresult(factory->CreateDecoderFromStream(stream.get(), nullptr,
        WICDecodeMetadataCacheOnDemand, decoder.put()));
    com_ptr<IWICBitmapFrameDecode> frame;
    check_hresult(decoder->GetFrame(0, frame.put()));
    render(factory.get(), frame.get(), side, out);
    return true;
}
}

int moi_player_cover(void *buffer, int length, int side) {
    if (side < 1 || side > 1024 || length < 1) return 0;
    auto hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (FAILED(hr) && hr != RPC_E_CHANGED_MODE) return 0;
    bool ok = false;
    try {
        std::string path(static_cast<const char *>(buffer), length);
        if (!path.compare(0, 10, "content://")) ok = false;
        else ok = load(path.c_str(), side, static_cast<BYTE *>(buffer));
    } catch (...) {}
    if (SUCCEEDED(hr)) CoUninitialize();
    return ok;
}
