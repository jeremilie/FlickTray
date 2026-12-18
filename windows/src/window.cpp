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
int selected = -1, wheel = 0;
bool dragging = false, over = false, paused = false;
POINT start;
double scale = 1;
int px(int v) { return int(v * scale + .5); }
int height() { return file_count() ? 92 + 44 * min(4, file_count()) : 148; }
void layout(bool center = false) {
  POINT p;
  GetCursorPos(&p);
  RECT r;
  GetWindowRect(win, &r);
  if (!center)
    p = {r.left, r.top};
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST), &mi);
  auto a = mi.rcWork;
  int w = px(268), h = px(height());
  int x = max(a.left, min(a.right - w, p.x - (center ? w / 2 : 0)));
  int y = max(a.top, min(a.bottom - h, p.y - (center ? h / 2 - 12 : 0)));
  SetWindowRgn(win, CreateRoundRectRgn(0, 0, w + 1, h + 1, px(34), px(34)),
               FALSE);
  SetWindowPos(win, HWND_TOPMOST, x, y, w, h, SWP_NOACTIVATE | SWP_SHOWWINDOW);
  InvalidateRect(win, nullptr, FALSE);
}
void closeTray() {
  dismiss();
  over = false;
  selected = -1;
  wheel = 0;
  ShowWindow(win, SW_HIDE);
}
void add(const wchar_t *p) {
  if (GetFileAttributesW(p) != INVALID_FILE_ATTRIBUTES)
    push_file(p, wcslen(p) + 1);
}
void paint() {
  PAINTSTRUCT ps;
  HDC screen = BeginPaint(win, &ps), dc = CreateCompatibleDC(screen);
  RECT bounds;
  GetClientRect(win, &bounds);
  auto bitmap = CreateCompatibleBitmap(screen, bounds.right, bounds.bottom);
  auto previous = SelectObject(dc, bitmap);
  auto box = [&](int x, int y, int w, int h, int radius, COLORREF color) {
    auto brush = CreateSolidBrush(color);
    auto b = SelectObject(dc, brush),
         pen = SelectObject(dc, GetStockObject(NULL_PEN));
    RoundRect(dc, px(x), px(y), px(x + w), px(y + h), px(radius * 2),
              px(radius * 2));
    SelectObject(dc, pen);
    SelectObject(dc, b);
    DeleteObject(brush);
  };
  const auto white = RGB(249, 250, 255), muted = RGB(197, 206, 223),
             blue = RGB(81, 108, 235);
  auto text = [&](wstring str, int x, int y, int w, int h, int size,
                  COLORREF color, bool bold = false, bool center = false) {
    HFONT font =
        CreateFontW(-px(size), 0, 0, 0, bold ? 600 : 400, 0, 0, 0,
                    DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
    auto old = SelectObject(dc, font);
    RECT rect{px(x), px(y), px(x + w), px(y + h)};
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, color);
    DrawTextW(dc, str.c_str(), -1, &rect,
              DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS |
                  (center ? DT_CENTER : DT_LEFT));
    SelectObject(dc, old);
    DeleteObject(font);
  };
  int n = file_count(), top = first_row(), h = height();
  box(0, 0, 268, h, 0, RGB(30, 34, 48));
  DrawIconEx(dc, px(13), px(10), notify.hIcon, px(23), px(23), 0, nullptr,
             DI_NORMAL);
  text(L"FlickTray", 43, 0, 160, 42, 16, white, true);
  text(L"×", 227, 0, 33, 42, 22, muted, false, true);
  if (!n || over) {
    box(10, 43, 248, h - 54, 12, over ? blue : RGB(49, 58, 81));
    text(L"↓", 10, 43 + (h - 54) / 2 - 34, 248, 34, 27, white, true, true);
    text(over ? L"Release to add" : L"Drop files here", 10, 43 + (h - 54) / 2,
         248, 30, 15, white, true, true);
  } else {
    for (int i = top; i < min(n, top + 4); i++) {
      int y = 43 + 44 * (i - top);
      wstring path = file_at(i);
      auto cut = path.find_last_of(L"\\/");
      box(10, y, 239, 41, 9, RGB(50, 56, 73));
      SHFILEINFOW info{};
      if (SHGetFileInfoW(path.c_str(), 0, &info, sizeof(info),
                         SHGFI_ICON | SHGFI_SMALLICON)) {
        DrawIconEx(dc, px(18), px(y + 9), info.hIcon, px(23), px(23), 0,
                   nullptr, DI_NORMAL);
        DestroyIcon(info.hIcon);
      }
      text(path.substr(cut + 1), 49, y + 2, 169, 19, 13, white, true);
      text(path.substr(0, cut), 49, y + 20, 169, 17, 11, muted);
      text(L"×", 220, y, 28, 41, 17, muted, false, true);
    }
    if (n > 4) {
      int thumb = max(24, 692 / n);
      box(255, 43, 5, 173, 2, RGB(66, 73, 94));
      box(255, 43 + (173 - thumb) * top / (n - 4), 5, thumb, 2, muted);
    }
    text(n > 4 ? to_wstring(top + 1) + L"–" + to_wstring(top + 4) + L" of " +
                     to_wstring(n)
               : to_wstring(n) + (n == 1 ? L" item" : L" items"),
         16, h - 43, 120, 34, 13, muted);
    if (n > 1) {
      box(137, h - 41, 119, 30, 15, blue);
      text(L"Drag all ↗", 137, h - 41, 119, 30, 14, white, true, true);
    }
  }
  BitBlt(screen, 0, 0, bounds.right, bounds.bottom, dc, 0, 0, SRCCOPY);
  SelectObject(dc, previous);
  DeleteObject(bitmap);
  DeleteDC(dc);
  EndPaint(win, &ps);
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
void dragOut(int index) {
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
bool shortcut(bool install) {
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
void tick() {
  static bool held = false, eligible = false;
  static ULONGLONG release = 0;
  POINT p;
  GetCursorPos(&p);
  bool down = GetAsyncKeyState(VK_LBUTTON) & 0x8000;
  if (down && !held) {
    HWND source = GetAncestor(WindowFromPoint(p), GA_ROOT);
    wchar_t name[128] = {};
    GetClassNameW(source, name, 128);
    eligible = !wcscmp(name, L"CabinetWClass") ||
               !wcscmp(name, L"ExploreWClass") || !wcscmp(name, L"Progman") ||
               !wcscmp(name, L"WorkerW");
  }
  held = down;
  GUITHREADINFO gui{sizeof(gui)};
  if (down && GetGUIThreadInfo(0, &gui) && (gui.flags & GUI_INMOVESIZE))
    eligible = false;
  auto now = GetTickCount64();
  if (gesture(eligible && down && !paused && !dragging, now / 1000.,
              p.x / scale, p.y / scale))
    layout(true);
  if (down || file_count() || !IsWindowVisible(win))
    release = 0;
  else if (!release)
    release = now;
  else if (now - release > 350)
    closeTray();
}
bool linked = false;
LRESULT CALLBACK proc(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
  static UINT taskbar = RegisterWindowMessageW(L"TaskbarCreated");
  if (msg == taskbar) {
    Shell_NotifyIconW(NIM_ADD, &notify);
    return 0;
  }
  switch (msg) {
  case WM_TIMER:
    tick();
    return 0;
  case WM_ERASEBKGND:
    return 1;
  case WM_PAINT:
    paint();
    return 0;
  case WM_COPYDATA: {
    auto copy = (COPYDATASTRUCT *)l;
    if (copy->dwData != 1234 || !copy->lpData || copy->cbData < 4 ||
        copy->cbData > 65536 || copy->cbData % 2)
      return FALSE;
    auto path = (wchar_t *)copy->lpData;
    if (path[copy->cbData / 2 - 1])
      return FALSE;
    add(path);
    if (file_count())
      layout(true);
    return TRUE;
  }
  case WM_DPICHANGED:
    scale = HIWORD(w) / 96.;
    if (IsWindowVisible(hwnd))
      layout();
    return 0;
  case WM_MOUSEWHEEL:
    wheel += GET_WHEEL_DELTA_WPARAM(w);
    scroll_rows(-wheel / 120);
    wheel %= 120;
    InvalidateRect(hwnd, nullptr, FALSE);
    return 0;
  case WM_LBUTTONDOWN: {
    int x = GET_X_LPARAM(l) / scale, y = GET_Y_LPARAM(l) / scale;
    selected = -1;
    if (y < 43) {
      if (x >= 228)
        closeTray();
      else
        SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
      return 0;
    }
    if (y >= height() - 41 && x >= 137 && file_count() > 1)
      selected = -2;
    else if (y < 43 + 44 * min(4, file_count()) && x < 249) {
      int i = first_row() + (y - 43) / 44;
      if (x >= 220) {
        remove_file(i);
        if (file_count())
          layout();
        else
          closeTray();
        return 0;
      }
      selected = i;
    }
    if (selected != -1) {
      GetCursorPos(&start);
      SetCapture(hwnd);
    }
    return 0;
  }
  case WM_MOUSEMOVE:
    if (selected != -1 && (w & MK_LBUTTON)) {
      POINT p;
      GetCursorPos(&p);
      if (abs(p.x - start.x) + abs(p.y - start.y) >= px(5)) {
        int i = selected;
        selected = -1;
        ReleaseCapture();
        dragOut(i);
      }
    }
    return 0;
  case WM_LBUTTONUP:
    if (GetCapture() == hwnd)
      ReleaseCapture();
    selected = -1;
    return 0;
  case WM_CAPTURECHANGED:
    selected = -1;
    return 0;
  case WM_CLOSE:
    closeTray();
    return 0;
  case trayMsg:
    if (l == WM_LBUTTONUP && file_count())
      layout(true);
    if (l == WM_RBUTTONUP || l == WM_LBUTTONUP && !file_count()) {
      HMENU menu = CreatePopupMenu();
      AppendMenuW(menu, MF_STRING, 1,
                  paused ? L"Resume shake detection"
                         : L"Pause shake detection");
      AppendMenuW(menu, MF_STRING, 2,
                  linked ? L"Remove Send to shortcut"
                         : L"Add Send to shortcut");
      AppendMenuW(menu, MF_STRING, 3, L"Quit FlickTray");
      POINT p;
      GetCursorPos(&p);
      SetForegroundWindow(hwnd);
      int cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, p.x, p.y,
                               0, hwnd, nullptr);
      DestroyMenu(menu);
      if (cmd == 1)
        paused = !paused;
      if (cmd == 2) {
        if (shortcut(!linked)) {
          linked = !linked;
          HKEY key;
          if (RegCreateKeyExW(HKEY_CURRENT_USER, L"Software\\FlickTray", 0,
                              nullptr, 0, KEY_WRITE, nullptr, &key,
                              nullptr) == ERROR_SUCCESS) {
            DWORD enabled = linked;
            RegSetValueExW(key, L"SendTo", 0, REG_DWORD, (BYTE *)&enabled,
                           sizeof(enabled));
            RegCloseKey(key);
          }
        } else
          MessageBoxW(hwnd, L"Could not change the Send to shortcut.",
                      L"FlickTray", MB_ICONWARNING);
      }
      if (cmd == 3)
        PostQuitMessage(0);
    }
    return 0;
  }
  return DefWindowProcW(hwnd, msg, w, l);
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
  scale = GetDpiForWindow(win) / 96.;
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
  linked = enabled && shortcut(true);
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
