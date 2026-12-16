#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <roapi.h>
#include <shlwapi.h>
#include <d3d11.h>
#include <windows.graphics.directx.direct3d11.interop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Core.h>
#include <winrt/Windows.Media.Playback.h>
#include <winrt/Windows.Graphics.DirectX.Direct3D11.h>
#include <atomic>
#include <memory>
#include "modules/playback/playback.h"

using namespace winrt;
using namespace winrt::Windows::Media::Playback;
using winrt::Windows::Graphics::DirectX::Direct3D11::IDirect3DSurface;

namespace {
// Decoder events can outlive a file change. Never let a retired player's
// events change the new one, and keep all rendering on the SDL thread.
struct Events {
    std::atomic<int> state{LOADING};
    std::atomic<bool> dirty{false};
};
std::shared_ptr<Events> events;
MediaPlayer player{nullptr};
bool apartment;
SDL_Texture *texture;
com_ptr<ID3D11Device> device;
com_ptr<ID3D11DeviceContext> context;
com_ptr<ID3D11Texture2D> target, staging;
IDirect3DSurface surface{nullptr};
int width, height;

void setup_frame(int w, int h) {
    moi_player_reset();
    if (!device) {
        auto result = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr,
            D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0, D3D11_SDK_VERSION, device.put(), nullptr, context.put());
        if (FAILED(result))
            check_hresult(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_WARP, nullptr,
                D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0, D3D11_SDK_VERSION, device.put(), nullptr, context.put()));
    }
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width = w; desc.Height = h; desc.MipLevels = desc.ArraySize = 1;
    desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
    desc.MiscFlags = D3D11_RESOURCE_MISC_SHARED;
    check_hresult(device->CreateTexture2D(&desc, nullptr, target.put()));
    check_hresult(CreateDirect3D11SurfaceFromDXGISurface(target.as<IDXGISurface>().get(),
        reinterpret_cast<::IInspectable **>(put_abi(surface))));
    desc.Usage = D3D11_USAGE_STAGING;
    desc.BindFlags = desc.MiscFlags = 0;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    check_hresult(device->CreateTexture2D(&desc, nullptr, staging.put()));
    width = w; height = h;
}

void close_player() {
    moi_player_reset();
    if (player) {
        auto old = std::move(player);
        try { old.Close(); } catch (...) {}
    }
    events.reset();
    context = nullptr;
    device = nullptr;
    if (apartment) { RoUninitialize(); apartment = false; }
}

int load_file(const char *path) {
    close_player();
    events = std::make_shared<Events>();
    auto state = events;
    auto hr = RoInitialize(RO_INIT_MULTITHREADED);
    if (hr != RPC_E_CHANGED_MODE) { check_hresult(hr); apartment = true; }
    wchar_t uri[32768];
    DWORD size = ARRAYSIZE(uri);
    auto file = to_hstring(path);
    if (!PathIsRelativeW(file.c_str()) && !PathIsURLW(file.c_str())) {
        check_hresult(UrlCreateFromPathW(file.c_str(), uri, &size, 0));
    } else {
        state->state = FAILED_MEDIA;
        return 0;
    }
    player = MediaPlayer();
    player.AutoPlay(false);
    player.IsVideoFrameServerEnabled(true);
    player.MediaOpened([state](auto const&, auto const&) {
        state->dirty = true;
        int expected = LOADING;
        state->state.compare_exchange_strong(expected, PAUSED);
    });
    player.MediaFailed([state](auto const&, auto const& args) {
        SDL_Log("moi: media failure %s", to_string(args.ErrorMessage()).c_str());
        state->state = FAILED_MEDIA;
    });
    player.MediaEnded([state](auto const&, auto const&) { state->state = ENDED; });
    player.VideoFrameAvailable([state](auto const&, auto const&) { state->dirty = true; });
    player.Source(winrt::Windows::Media::Core::MediaSource::CreateFromUri(winrt::Windows::Foundation::Uri(uri)));
    return 1;
}
}

void moi_player_reset(void) {
    if (texture) SDL_DestroyTexture(texture);
    texture = nullptr;
    target = nullptr; surface = nullptr; staging = nullptr;
    width = height = 0;
    if (events) events->dirty = true;
}

double moi_player_command(int op, const char *path, double value) {
    try {
        if (op == STOP) { close_player(); return 1; }
        if (op == LOAD) return load_file(path);
        if (op == STATE) return events ? events->state.load() : EMPTY;
        if (!player || !events || events->state == FAILED_MEDIA) return 0;
        auto session = player.PlaybackSession();
        switch (op) {
        case PLAY:
            if (events->state == ENDED) session.Position(winrt::Windows::Foundation::TimeSpan(0));
            player.Play(); events->state = PLAYING; break;
        case PAUSE:
            player.Pause();
            if (events->state == PLAYING) events->state = PAUSED;
            break;
        case SEEK:
            session.Position(winrt::Windows::Foundation::TimeSpan((int64_t)(value * 1e7)));
            if (events->state == ENDED) events->state = PAUSED;
            break;
        case VOLUME: player.Volume(value); break;
        case RATE: session.PlaybackRate(value); break;
        case POSITION: return session.Position().count() / 1e7;
        case DURATION: return session.NaturalDuration().count() / 1e7;
        case WIDTH: return session.NaturalVideoWidth();
        case HEIGHT: return session.NaturalVideoHeight();
        default: return 0;
        }
        return 1;
    } catch (hresult_error const& e) {
        SDL_Log("moi: player %d: %s", op, to_string(e.message()).c_str());
    } catch (...) {}
    if (events && op != RATE) events->state = FAILED_MEDIA;
    return 0;
}

int moi_player_display(SDL_Renderer *renderer, const SDL_FRect *rect) {
    if (!player || rect->w <= 0 || rect->h <= 0 || !events || events->state == FAILED_MEDIA) return 0;
    try {
        if (events->dirty.exchange(false) || !texture) {
            auto session = player.PlaybackSession();
            int w = session.NaturalVideoWidth(), h = session.NaturalVideoHeight();
            if (!w || !h) return 0;
            // Bound readback even for 4K sources. Only transfer new decoded frames.
            double scale = std::min(1.0, std::min(1920.0 / w, 1080.0 / h));
            w = std::max(1, (int)(w * scale)); h = std::max(1, (int)(h * scale));
            if (width != w || height != h) setup_frame(w, h);
            player.CopyFrameToVideoSurface(surface);
            context->CopyResource(staging.get(), target.get());
            if (!texture) texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_BGRA32,
                                                        SDL_TEXTUREACCESS_STREAMING, w, h);
            if (!texture) return 0;
            D3D11_MAPPED_SUBRESOURCE map{};
            check_hresult(context->Map(staging.get(), 0, D3D11_MAP_READ, 0, &map));
            bool ok = SDL_UpdateTexture(texture, nullptr, map.pData, map.RowPitch);
            context->Unmap(staging.get(), 0);
            if (!ok) return 0;
            SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_NONE);
        }
        SDL_SetTextureColorModFloat(texture, moi_player_gain, moi_player_gain, moi_player_gain);
        return SDL_RenderTexture(renderer, texture, nullptr, rect);
    } catch (hresult_error const& e) {
        SDL_Log("moi: video frame: %s", to_string(e.message()).c_str());
        if (events) events->state = FAILED_MEDIA;
    } catch (...) {}
    return 0;
}
