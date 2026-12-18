#define _WIN32_WINNT 0x0A00
#define WINVER 0x0A00
#define NOMINMAX
#include <algorithm>
#include <shlobj.h>
#include <shobjidl.h>
#include <string>
#include <vector>
#include <windows.h>
#include <windowsx.h>
using namespace std;
extern "C" {
bool gesture(bool, double, double, double);
void push_file(const wchar_t *, size_t);
const wchar_t *file_at(size_t);
int file_count(), first_row();
void scroll_rows(int), remove_file(size_t), dismiss();
}
constexpr wchar_t cls[] = L"FlickTray.Window.1";
constexpr UINT trayMsg = WM_APP + 1;
HWND win;
NOTIFYICONDATAW notify{};
bool dragging=false, over=false;
extern "C" {
void layout(bool center=false);
void closeTray();
void add(const wchar_t *);
LRESULT CALLBACK proc(HWND,UINT,WPARAM,LPARAM);
void init_ui(HWND,HICON,double,bool);
bool is_dragging(){return dragging;}
bool is_over(){return over;}
void reset_hover(){over=false;}
void restore_icon(){Shell_NotifyIconW(NIM_ADD,&notify);}
}
struct DropTarget : IDropTarget {
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void **p) override {
    if (!p)
      return E_POINTER;
    *p = nullptr;
    if (id != IID_IUnknown && id != IID_IDropTarget)
      return E_NOINTERFACE;
    *p = static_cast<IDropTarget *>(this);
    AddRef();
    return S_OK;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return 2; }
  ULONG STDMETHODCALLTYPE Release() override { return 1; }
  FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject *data, DWORD, POINTL,
                                      DWORD *effect) override {
    over = !dragging && data->QueryGetData(&format) == S_OK;
    *effect &= over ? DROPEFFECT_COPY : 0;
    InvalidateRect(win, nullptr, FALSE);
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD *effect) override {
    *effect &= over ? DROPEFFECT_COPY : 0;
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE DragLeave() override {
    over = false;
    InvalidateRect(win, nullptr, FALSE);
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE Drop(IDataObject *data, DWORD, POINTL,
                                 DWORD *effect) override {
    STGMEDIUM st{};
    bool accept = over && (*effect & DROPEFFECT_COPY);
    *effect = DROPEFFECT_NONE;
    if (accept && SUCCEEDED(data->GetData(&format, &st))) {
      HDROP drop = (HDROP)st.hGlobal;
      UINT total = DragQueryFileW(drop, 0xffffffff, nullptr, 0);
      for (UINT i = 0; i < total; i++) {
        vector<wchar_t> buf(1 + DragQueryFileW(drop, i, nullptr, 0));
        if (DragQueryFileW(drop, i, buf.data(), buf.size()))
          add(buf.data());
      }
      ReleaseStgMedium(&st);
      if (file_count())
        *effect = DROPEFFECT_COPY;
    }
    DragLeave();
    if (file_count())
      layout();
    return S_OK;
  }
} target;
extern "C" void dragOut(int index) {
  vector<PCIDLIST_ABSOLUTE> ids;
  vector<wstring> paths;
  for (int i = 0; i < file_count(); i++)
    if (index == -2 || i == index) {
      wstring p = file_at(i);
      PIDLIST_ABSOLUTE id = ILCreateFromPathW(p.c_str());
      if (id) {
        ids.push_back(id);
        paths.push_back(p);
      }
    }
  if (ids.empty()) {
    MessageBeep(MB_ICONWARNING);
    return;
  }
  dragging = true;
  IShellItemArray *array = nullptr;
  if (SUCCEEDED(
          SHCreateShellItemArrayFromIDLists(ids.size(), ids.data(), &array))) {
    IDataObject *data = nullptr;
    if (SUCCEEDED(array->BindToHandler(nullptr, BHID_DataObject,
                                       IID_PPV_ARGS(&data)))) {
      DWORD result = 0;
      if (SHDoDragDrop(win, data, nullptr, DROPEFFECT_COPY, &result) ==
              DRAGDROP_S_DROP &&
          (result & DROPEFFECT_COPY)) {
        for (int i = file_count() - 1; i >= 0; i--)
          if (find(paths.begin(), paths.end(), file_at(i)) != paths.end())
            remove_file(i);
        if (file_count())
          layout();
        else
          closeTray();
      }
      data->Release();
    }
    array->Release();
  }
  for (auto id : ids)
    CoTaskMemFree((void *)id);
  dragging = false;
}
extern "C" bool shortcut(bool install) {
  wchar_t folder[MAX_PATH], exe[32768];
  if (FAILED(SHGetFolderPathW(nullptr, CSIDL_SENDTO, nullptr, 0, folder)))
    return false;
  wstring path = wstring(folder) + L"\\FlickTray.lnk";
  if (!install)
    return DeleteFileW(path.c_str()) != 0;
  GetModuleFileNameW(nullptr, exe, 32768);
  IShellLinkW *link = nullptr;
  bool ok = false;
  if (SUCCEEDED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                 IID_PPV_ARGS(&link)))) {
    IPersistFile *file = nullptr;
    if (SUCCEEDED(link->SetPath(exe)) &&
        SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&file)))) {
      ok = SUCCEEDED(file->Save(path.c_str(), TRUE));
      file->Release();
    }
    link->Release();
  }
  return ok;
}
int WINAPI wWinMain(HINSTANCE app, HINSTANCE, PWSTR, int) {
  SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  if (FAILED(OleInitialize(nullptr)))
    return 1;
  int argc = 0;
  auto args = CommandLineToArgvW(GetCommandLineW(), &argc);
  HANDLE mutex = CreateMutexW(nullptr, TRUE, L"Local\\FlickTray.Start.1");
  if (GetLastError() == ERROR_ALREADY_EXISTS)
    WaitForSingleObject(mutex, 5000);
  if (HWND old = FindWindowW(cls, nullptr)) {
    ReleaseMutex(mutex);
    for (int i = 1; i < argc; i++) {
      COPYDATASTRUCT data{1234, (DWORD)((wcslen(args[i]) + 1) * 2), args[i]};
      SendMessageW(old, WM_COPYDATA, 0, (LPARAM)&data);
    }
    return 0;
  }
  WNDCLASSW wc{};
  wc.lpfnWndProc = proc;
  wc.hInstance = app;
  wc.lpszClassName = cls;
  wc.hIcon = LoadIconW(app, MAKEINTRESOURCEW(1));
  wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
  RegisterClassW(&wc);
  win = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_LAYERED, cls,
                        L"FlickTray", WS_POPUP, 0, 0, 268, 148, nullptr,
                        nullptr, app, nullptr);
  if (!win || FAILED(RegisterDragDrop(win, &target))) {
    MessageBoxW(nullptr, L"Could not start file drops.", L"FlickTray",
                MB_ICONERROR);
    return 1;
  }
  ReleaseMutex(mutex);

  SetLayeredWindowAttributes(win, 0, 235, LWA_ALPHA);
  notify.cbSize = sizeof(notify);
  notify.hWnd = win;
  notify.uID = 1;
  notify.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  notify.hIcon = wc.hIcon;
  notify.uCallbackMessage = trayMsg;
  wcscpy_s(notify.szTip, L"FlickTray • Shake a file in Explorer");
  Shell_NotifyIconW(NIM_ADD, &notify);
  DWORD enabled = 1, bytes = sizeof(enabled);
  RegGetValueW(HKEY_CURRENT_USER, L"Software\\FlickTray", L"SendTo",
               RRF_RT_REG_DWORD, nullptr, &enabled, &bytes);
  init_ui(win,wc.hIcon,GetDpiForWindow(win)/96.,enabled && shortcut(true));
  for (int i = 1; i < argc; i++)
    add(args[i]);
  LocalFree(args);
  if (file_count())
    layout(true);
  SetTimer(win, 1, 16, nullptr);
  MSG msg;
  while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
    TranslateMessage(&msg);
    DispatchMessageW(&msg);
  }
  Shell_NotifyIconW(NIM_DELETE, &notify);
  RevokeDragDrop(win);
  DestroyWindow(win);
  OleUninitialize();
  return 0;
}
