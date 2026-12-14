// Small Win32 host, no local web server. Both views share the same mapped
// HTTPS origin. Only fixed, bundled pages can receive WebView messages.
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#define _UNICODE
#define COBJMACROS
#include <windows.h>
#include <shellapi.h>
#include <strsafe.h>
#include <WebView2.h>

#define ORIGIN L"https://facecapt.invalid/"
#define HOME ORIGIN L"index.html"
#define OUTPUT ORIGIN L"output.html"
#define CLASS_NAME L"FaceCapt.Denia"
#define FALLBACK (WM_APP+1)
#define OPEN_OUTPUT (WM_APP+2)
#define PATH_CAP 32768

typedef struct {
    HWND hwnd;
    ICoreWebView2Controller *controller;
    ICoreWebView2 *view;
    BOOL creating;
} Window;
static Window mainWin, output;
static ICoreWebView2Environment *environment;
static HINSTANCE module;
static WCHAR folder[PATH_CAP], entry[PATH_CAP];

// Singletons have process lifetime. Each handler must also support IUnknown.
#define HANDLER(T, name, args) \
static HRESULT STDMETHODCALLTYPE name##Invoke(T *self, args); \
static HRESULT STDMETHODCALLTYPE name##Query(T *self,REFIID riid,void **out) { \
    if (!out) return E_POINTER; \
    *out=NULL; \
    if (!IsEqualIID(riid,&IID_IUnknown) && !IsEqualIID(riid,&IID_##T)) return E_NOINTERFACE; \
    *out=self; return S_OK; \
} \
static ULONG STDMETHODCALLTYPE name##Add(T *self) {return 2;} \
static ULONG STDMETHODCALLTYPE name##Release(T *self) {return 1;} \
static T##Vtbl name##Table={name##Query,name##Add,name##Release,name##Invoke}; \
static T name={&name##Table}; \
static HRESULT STDMETHODCALLTYPE name##Invoke(T *self, args)

#define NAV_ARGS ICoreWebView2 *sender, ICoreWebView2NavigationStartingEventArgs *args
HANDLER(ICoreWebView2NavigationStartingEventHandler, navigation, NAV_ARGS) {
    LPWSTR uri=NULL;
    if (FAILED(ICoreWebView2NavigationStartingEventArgs_get_Uri(args,&uri)) || !uri ||
        wcscmp(uri, sender==mainWin.view ? HOME : OUTPUT)!=0)
        ICoreWebView2NavigationStartingEventArgs_put_Cancel(args,TRUE);
    CoTaskMemFree(uri);
    return S_OK;
}

#define POP_ARGS ICoreWebView2 *sender, ICoreWebView2NewWindowRequestedEventArgs *args
HANDLER(ICoreWebView2NewWindowRequestedEventHandler, popup, POP_ARGS) {
    return ICoreWebView2NewWindowRequestedEventArgs_put_Handled(args,TRUE);
}

static void notify(PCWSTR msg) {
    if (mainWin.view) ICoreWebView2_PostWebMessageAsString(mainWin.view,msg);
}

#define MESSAGE_ARGS ICoreWebView2 *sender, ICoreWebView2WebMessageReceivedEventArgs *args
HANDLER(ICoreWebView2WebMessageReceivedEventHandler, message, MESSAGE_ARGS) {
    LPWSTR msg=NULL,src=NULL;
    if (SUCCEEDED(ICoreWebView2WebMessageReceivedEventArgs_get_Source(args,&src)) && src &&
        SUCCEEDED(ICoreWebView2WebMessageReceivedEventArgs_TryGetWebMessageAsString(args,&msg)) && msg) {
        if (sender==mainWin.view && !wcscmp(src,HOME)) {
            if (!wcscmp(msg,L"open")) PostMessageW(mainWin.hwnd,OPEN_OUTPUT,0,0);
            if (!wcscmp(msg,L"close") && output.hwnd) PostMessageW(output.hwnd,WM_CLOSE,0,0);
            if (!wcsncmp(msg,L"pose:",5) && output.view)
                ICoreWebView2_PostWebMessageAsString(output.view,msg);
        } else if (sender==output.view && !wcscmp(src,OUTPUT) && !wcscmp(msg,L"ready")) {
            notify(L"ready");
        }
    }
    CoTaskMemFree(msg); CoTaskMemFree(src);
    return S_OK;
}

static void resize(Window *w) {
    if (!w->controller || !w->hwnd) return;
    RECT r;
    GetClientRect(w->hwnd,&r);
    ICoreWebView2Controller_put_Bounds(w->controller,r);
    ICoreWebView2Controller_put_IsVisible(w->controller,!IsIconic(w->hwnd));
}
static HRESULT setup(Window *w, HRESULT hr, ICoreWebView2Controller *controller) {
    w->creating=FALSE;
    if (!w->hwnd) return S_OK;
    if (FAILED(hr) || !controller) goto fail;
    ICoreWebView2Controller_AddRef(controller);
    w->controller=controller;
    if (FAILED(ICoreWebView2Controller_get_CoreWebView2(controller,&w->view))) goto fail;
    ICoreWebView2 *view=w->view;
    ICoreWebView2_3 *v3=NULL;
    if (FAILED(ICoreWebView2_QueryInterface(view,&IID_ICoreWebView2_3,(void**)&v3))) goto fail;
    hr=ICoreWebView2_3_SetVirtualHostNameToFolderMapping(v3,L"facecapt.invalid",folder,
        COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_DENY);
    ICoreWebView2_3_Release(v3);
    if (FAILED(hr)) goto fail;
    ICoreWebView2Settings *settings=NULL;
    if (SUCCEEDED(ICoreWebView2_get_Settings(view,&settings))) {
        ICoreWebView2Settings_put_AreDefaultContextMenusEnabled(settings,FALSE);
        ICoreWebView2Settings_put_IsStatusBarEnabled(settings,FALSE);
        ICoreWebView2Settings_put_IsZoomControlEnabled(settings,FALSE);
        ICoreWebView2Settings_put_AreHostObjectsAllowed(settings,FALSE);
        ICoreWebView2Settings_Release(settings);
    }
    EventRegistrationToken token;
    if (FAILED(ICoreWebView2_add_NavigationStarting(view,&navigation,&token)) ||
        FAILED(ICoreWebView2_add_NewWindowRequested(view,&popup,&token)) ||
        FAILED(ICoreWebView2_add_WebMessageReceived(view,&message,&token))) goto fail;
    resize(w);
    if (SUCCEEDED(ICoreWebView2_Navigate(view,w==&mainWin?HOME:OUTPUT))) return S_OK;
fail:
    PostMessageW(w->hwnd,w==&mainWin?FALLBACK:WM_CLOSE,0,0);
    return S_OK;
}

#define CONTROLLER_ARGS HRESULT hr, ICoreWebView2Controller *controller
HANDLER(ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, mainCreated, CONTROLLER_ARGS) {
    return setup(&mainWin,hr,controller);
}
HANDLER(ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, outputCreated, CONTROLLER_ARGS) {
    return setup(&output,hr,controller);
}

#define ENV_ARGS HRESULT hr, ICoreWebView2Environment *env
HANDLER(ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, created, ENV_ARGS) {
    if (!mainWin.hwnd) return S_OK;
    if (SUCCEEDED(hr) && env) {
        environment=env; ICoreWebView2Environment_AddRef(env);
        if (SUCCEEDED(ICoreWebView2Environment_CreateCoreWebView2Controller(env,mainWin.hwnd,&mainCreated)))
            return S_OK;
    }
    PostMessageW(mainWin.hwnd,FALLBACK,0,0);
    return S_OK;
}

static HWND createWindow(Window *w, PCWSTR title, int width, int height) {
    RECT work, frame={0};
    SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0);
    DWORD style=WS_OVERLAPPEDWINDOW;
    UINT dpi=GetDpiForSystem();
    AdjustWindowRectExForDpi(&frame,style,FALSE,0,dpi);
    int sw=work.right-work.left, sh=work.bottom-work.top;
    int fw=frame.right-frame.left, fh=frame.bottom-frame.top;
    int cx=min(sw-16,MulDiv(width,dpi,96)+fw), cy=min(sh-16,MulDiv(height,dpi,96)+fh);
    if (w==&output) {
        cx=min(cx-fw,(cy-fh)*16/9)+fw;
        cy=(cx-fw)*9/16+fh;
    }
    return CreateWindowExW(0,CLASS_NAME,title,style,work.left+(sw-cx)/2,work.top+(sh-cy)/2,
                           cx,cy,NULL,NULL,module,w);
}

static LRESULT CALLBACK procedure(HWND hwnd,UINT msg,WPARAM wp,LPARAM lp) {
    Window *w=(Window*)GetWindowLongPtrW(hwnd,GWLP_USERDATA);
    if (msg==WM_NCCREATE) {
        w=(Window*)((CREATESTRUCTW*)lp)->lpCreateParams;
        w->hwnd=hwnd;
        SetWindowLongPtrW(hwnd,GWLP_USERDATA,(LONG_PTR)w);
    }
    if (!w) return DefWindowProcW(hwnd,msg,wp,lp);
    switch (msg) {
    case WM_GETMINMAXINFO: {
        MINMAXINFO *mm=(MINMAXINFO*)lp;
        mm->ptMinTrackSize.x=MulDiv(w==&mainWin?780:480,GetDpiForWindow(hwnd),96);
        mm->ptMinTrackSize.y=MulDiv(w==&mainWin?560:300,GetDpiForWindow(hwnd),96);
        return 0;
    }
    case WM_DPICHANGED: {
        RECT *r=(RECT*)lp;
        SetWindowPos(hwnd,NULL,r->left,r->top,r->right-r->left,r->bottom-r->top,SWP_NOZORDER|SWP_NOACTIVATE);
        return 0;
    }
    case WM_MOVE:
        if (w->controller) ICoreWebView2Controller_NotifyParentWindowPositionChanged(w->controller);
        break;
    case WM_SIZE:
        if(w==&mainWin && wp==SIZE_MINIMIZED) {
            notify(L"minimize");
            if(output.hwnd) PostMessageW(output.hwnd,WM_CLOSE,0,0);
        }
        resize(w); return 0;
    case WM_SETFOCUS:
        if(w->controller) ICoreWebView2Controller_MoveFocus(w->controller,COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
        return 0;
    case OPEN_OUTPUT:
        if(output.hwnd) { ShowWindow(output.hwnd,SW_RESTORE); SetForegroundWindow(output.hwnd); }
        else if (!output.creating && environment) {
            if (!createWindow(&output,L"FaceCapt · 会议画面",960,540)) { notify(L"closed"); return 0; }
            output.creating=TRUE;
            ShowWindow(output.hwnd,SW_SHOW);
            if (FAILED(ICoreWebView2Environment_CreateCoreWebView2Controller(environment,output.hwnd,&outputCreated))) {
                output.creating=FALSE; DestroyWindow(output.hwnd);
            }
        }
        return 0;
    case FALLBACK:
        if ((INT_PTR)ShellExecuteW(hwnd,L"open",entry,NULL,folder,SW_SHOWNORMAL)<=32)
            MessageBoxW(hwnd,L"请用 Edge 或 Chrome 打开 Runtime 文件夹里的 index.html。",L"FaceCapt",MB_ICONINFORMATION);
        DestroyWindow(hwnd); return 0;
    case WM_DESTROY:
        if (w==&mainWin && output.hwnd) DestroyWindow(output.hwnd);
        if(w->controller) ICoreWebView2Controller_Close(w->controller);
        if(w->view) ICoreWebView2_Release(w->view);
        if(w->controller) ICoreWebView2Controller_Release(w->controller);
        w->hwnd=NULL; w->controller=NULL; w->view=NULL;
        if(w==&mainWin) PostQuitMessage(0);
        else notify(L"closed");
        return 0;
    }
    return DefWindowProcW(hwnd,msg,wp,lp);
}

int WINAPI wWinMain(HINSTANCE instance,HINSTANCE previous,LPWSTR cmd,int show) {
    module=instance;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    if (FAILED(CoInitializeEx(NULL,COINIT_APARTMENTTHREADED))) return 1;
    static WCHAR loaderPath[PATH_CAP], profile[PATH_CAP];
    DWORD n=GetModuleFileNameW(NULL,folder,PATH_CAP);
    if(!n || n>=PATH_CAP || !wcsrchr(folder,L'\\')) return 1;
    *wcsrchr(folder,L'\\')=0;
    if(FAILED(StringCchCatW(folder,PATH_CAP,L"\\Runtime")) ||
       FAILED(StringCchPrintfW(entry,PATH_CAP,L"%ls\\index.html",folder)) ||
       FAILED(StringCchPrintfW(loaderPath,PATH_CAP,L"%ls\\WebView2Loader.dll",folder)) ||
       GetFileAttributesW(entry)==INVALID_FILE_ATTRIBUTES) {
        MessageBoxW(NULL,L"请先完整解压 FaceCapt 文件夹，保留旁边的 Runtime 目录。",L"FaceCapt",MB_ICONERROR);
        return 1;
    }
    WNDCLASSW wc={0};
    wc.hInstance=module; wc.lpfnWndProc=procedure; wc.lpszClassName=CLASS_NAME;
    wc.hIcon=LoadIconW(module,MAKEINTRESOURCEW(1));
    wc.hCursor=LoadCursorW(NULL,IDC_ARROW);
    wc.hbrBackground=(HBRUSH)(COLOR_WINDOW+1);
    if (!RegisterClassW(&wc) || !createWindow(&mainWin,L"FaceCapt  ·  达妮娅",1110,778)) return 1;
    ShowWindow(mainWin.hwnd,show);
    HMODULE loader=LoadLibraryExW(loaderPath,NULL,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
    typedef HRESULT (WINAPI *CreateFn)(PCWSTR,PCWSTR,ICoreWebView2EnvironmentOptions*,ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler*);
    CreateFn create=loader?(CreateFn)GetProcAddress(loader,"CreateCoreWebView2EnvironmentWithOptions"):NULL;
    DWORD size=GetEnvironmentVariableW(L"LOCALAPPDATA",profile,PATH_CAP);
    if (!create || !size || size>=PATH_CAP || FAILED(StringCchCatW(profile,PATH_CAP,L"\\FaceCapt\\WebView2")) ||
        FAILED(create(NULL,profile,NULL,&created)))
        PostMessageW(mainWin.hwnd,FALLBACK,0,0);
    MSG msg;
    while(GetMessageW(&msg,NULL,0,0)>0) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    if (environment) ICoreWebView2Environment_Release(environment);
    CoUninitialize();
    return 0;
}
