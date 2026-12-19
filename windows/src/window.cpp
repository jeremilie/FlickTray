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
int file_count(), first_row(), total_count();
void scroll_rows(int), remove_file(size_t), dismiss();
}
constexpr wchar_t cls[] = L"FlickTray.Window.1";
constexpr UINT trayMsg = WM_APP + 1;
thread_local HWND win;
NOTIFYICONDATAW notify{};
thread_local bool dragging=false, over=false;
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
// A native edit control provides text selection, paste, and IME input.
thread_local HWND edit=nullptr;
thread_local HFONT editFont=nullptr;
thread_local WNDPROC originalEdit=nullptr;
thread_local int fontHeight=0;
LRESULT CALLBACK searchProc(HWND h,UINT msg,WPARAM w,LPARAM l){
  if(msg==WM_KEYDOWN && w==VK_ESCAPE){SetWindowTextW(h,L"");return 0;}
  if(msg==WM_MOUSEWHEEL)return SendMessageW(win,msg,w,l);
  if(msg==WM_NCDESTROY){DeleteObject(editFont);editFont=nullptr;edit=nullptr;}
  return CallWindowProcW(originalEdit,h,msg,w,l);
}
extern "C" void position_search(bool visible,double scale){
  if(!visible){if(edit)ShowWindow(edit,SW_HIDE);return;}
  auto px=[scale](int v){return int(v*scale+.5);};
  if(!edit){
    edit=CreateWindowExW(0,L"EDIT",L"",WS_CHILD|ES_LEFT|ES_AUTOHSCROLL|WS_TABSTOP,0,0,0,0,win,(HMENU)801,GetModuleHandleW(nullptr),nullptr);
    originalEdit=(WNDPROC)SetWindowLongPtrW(edit,GWLP_WNDPROC,(LONG_PTR)searchProc);
    SendMessageW(edit,0x1501,TRUE,(LPARAM)L"Search files and folders");
  }
  if(fontHeight!=px(14)){
    fontHeight=px(14);
    HFONT font=CreateFontW(-fontHeight,0,0,0,400,0,0,0,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,L"Segoe UI");
    SendMessageW(edit,WM_SETFONT,(WPARAM)font,TRUE);
    if(editFont)DeleteObject(editFont);
    editFont=font;
  }
  SetWindowPos(edit,nullptr,px(20),px(49),px(207),px(19),SWP_NOZORDER|SWP_NOACTIVATE|SWP_SHOWWINDOW);
}
extern "C" void reset_search(){
  if(edit&&GetWindowTextLengthW(edit))SetWindowTextW(edit,L"");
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
      if (total_count())
        *effect = DROPEFFECT_COPY;
    }
    DragLeave();
    if (total_count())
      layout();
    return S_OK;
  }
};
thread_local DropTarget target;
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
        if (total_count())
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
// Each additional tray gets its own STA, message pump, OLE target and Rust TLS.
constexpr wchar_t extraClass[]=L"FlickTray.Shelf.2";
extern "C" void run_extra(){
 if(FAILED(OleInitialize(nullptr)))return;
 HINSTANCE app=GetModuleHandleW(nullptr);
 win=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_TOPMOST|WS_EX_LAYERED,extraClass,
  L"FlickTray",WS_POPUP|WS_CLIPCHILDREN,0,0,268,148,nullptr,nullptr,app,nullptr);
 if(win&&SUCCEEDED(RegisterDragDrop(win,&target))){
  init_ui(win,LoadIconW(app,MAKEINTRESOURCEW(1)),GetDpiForWindow(win)/96.,false);
  SetLayeredWindowAttributes(win,0,235,LWA_ALPHA);
  layout(true);
  SetTimer(win,1,30,nullptr);
  MSG msg;
  while(GetMessageW(&msg,nullptr,0,0)>0){TranslateMessage(&msg);DispatchMessageW(&msg);}
  RevokeDragDrop(win);
 }
 if(win)DestroyWindow(win);
 OleUninitialize();
}
extern "C" bool pick_folder(wchar_t *buffer,size_t capacity,bool moving){
 IFileOpenDialog *picker=nullptr;
 if(FAILED(CoCreateInstance(CLSID_FileOpenDialog,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&picker))))return false;
 bool ok=false;
 picker->SetOptions(FOS_PICKFOLDERS|FOS_FORCEFILESYSTEM|FOS_PATHMUSTEXIST|FOS_NOCHANGEDIR);
 picker->SetTitle(moving?L"Move originals to this folder":L"Choose destination folder");
 picker->SetOkButtonLabel(moving?L"Move":L"Select folder");
 IShellItem *folder=nullptr;
 if(SUCCEEDED(picker->Show(win))&&SUCCEEDED(picker->GetResult(&folder))){
  PWSTR path=nullptr;
  if(SUCCEEDED(folder->GetDisplayName(SIGDN_FILESYSPATH,&path))){
   ok=wcscpy_s(buffer,capacity,path)==0;CoTaskMemFree(path);
  }
  folder->Release();
 }
 picker->Release();return ok;
}
extern "C" bool transfer(const wchar_t *from,const wchar_t *to,bool moving){
 // The shell requires two trailing nul characters for each list.
 wstring src(from),dst(to);
 src.push_back(0);dst.push_back(0);
 SHFILEOPSTRUCTW op{};
 op.hwnd=win;op.wFunc=moving?FO_MOVE:FO_COPY;
 op.pFrom=src.c_str();op.pTo=dst.c_str();op.fFlags=FOF_ALLOWUNDO|FOF_NOCONFIRMMKDIR;
 return SHFileOperationW(&op)==0&&!op.fAnyOperationsAborted;
}
extern "C" bool thumbnail(HDC dc,const wchar_t *path,int x,int y,int side){
 IShellItemImageFactory *factory=nullptr;
 if(FAILED(SHCreateItemFromParsingName(path,nullptr,IID_PPV_ARGS(&factory))))return false;
 HBITMAP bitmap=nullptr;
 HRESULT hr=factory->GetImage({side,side},SIIGBF_THUMBNAILONLY,&bitmap);
 factory->Release();
 if(FAILED(hr)||!bitmap)return false;
 BITMAP info{};GetObjectW(bitmap,sizeof(info),&info);
 HDC source=CreateCompatibleDC(dc);auto old=SelectObject(source,bitmap);
 int w=info.bmWidth,h=info.bmHeight;
 if(w&&h){
  double factor=double(side)/max(w,h);int width=max(1,int(factor*w)),height=max(1,int(factor*h));
  StretchBlt(dc,x+(side-width)/2,y+(side-height)/2,width,height,source,0,0,w,h,SRCCOPY);
 }
 SelectObject(source,old);DeleteDC(source);DeleteObject(bitmap);return true;
}
extern "C" void shell_options(const wchar_t *path){
 PIDLIST_ABSOLUTE id=ILCreateFromPathW(path);
 if(!id)return;
 PCUITEMID_CHILD child=nullptr;IShellFolder *parent=nullptr;
 if(SUCCEEDED(SHBindToParent(id,IID_PPV_ARGS(&parent),&child))){
  IContextMenu *menu=nullptr;
  if(SUCCEEDED(parent->GetUIObjectOf(win,1,&child,IID_IContextMenu,nullptr,(void**)&menu))){
   HMENU popup=CreatePopupMenu();
   if(SUCCEEDED(menu->QueryContextMenu(popup,0,1,0x7fff,CMF_NORMAL))){
    POINT p;GetCursorPos(&p);
    int command=TrackPopupMenu(popup,TPM_RETURNCMD|TPM_RIGHTBUTTON,p.x,p.y,0,win,nullptr);
    if(command){
     CMINVOKECOMMANDINFO info{};info.cbSize=sizeof(info);info.hwnd=win;
     info.lpVerb=MAKEINTRESOURCEA(command-1);info.nShow=SW_SHOWNORMAL;menu->InvokeCommand(&info);
    }
   }
   DestroyMenu(popup);menu->Release();
  }
  parent->Release();
 }
 CoTaskMemFree(id);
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
  wc.lpszClassName=extraClass;RegisterClassW(&wc);
  win = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_LAYERED, cls,
                        L"FlickTray", WS_POPUP|WS_CLIPCHILDREN, 0, 0, 268, 148, nullptr,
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
  if (total_count())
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
