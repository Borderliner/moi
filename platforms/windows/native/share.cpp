#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <shobjidl_core.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.ApplicationModel.DataTransfer.h>

using namespace winrt;
using namespace Windows::ApplicationModel::DataTransfer;

// Windows exposes opening and data requests, but no reliable dismissal
// event. Keep just the current text on the window's transfer manager.
extern "C" int moi_windows_share(HWND window, const char *title, const char *body) {
    try {
        static DataTransferManager manager{nullptr};
        static event_token token{};
        auto factory = get_activation_factory<DataTransferManager, IDataTransferManagerInterop>();
        if (manager) manager.DataRequested(token);
        manager = nullptr;
        check_hresult(factory->GetForWindow(window, guid_of<DataTransferManager>(), put_abi(manager)));
        token = manager.DataRequested([subject = to_hstring(title), content = to_hstring(body)]
            (DataTransferManager const&, DataRequestedEventArgs const& args) {
                auto data = args.Request().Data();
                data.Properties().Title(subject);
                data.SetText(content);
            });
        check_hresult(factory->ShowShareUIForWindow(window));
        return 1;
    } catch (const hresult_error&) { return 0; }
}
