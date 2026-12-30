#pragma once
#include <dwmapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windows.h>

#include <string>

#include "resource.h"

namespace desktop {
using V = flutter::EncodableValue;
using List = flutter::EncodableList;
using Bytes = std::vector<uint8_t>;
using Reply = flutter::MethodResult<V>;
using Channel = flutter::MethodChannel<V>;
inline std::unique_ptr<Channel> channel;
inline HWND window;
inline NOTIFYICONDATAW icon{};
inline bool editing = false, visible = false, tray = false, hot = false,
            backup = false;
inline LONG_PTR style;
inline WINDOWPLACEMENT placement{};
inline UINT restart = RegisterWindowMessageW(L"TaskbarCreated");
inline constexpr UINT notify = WM_APP + 47;
inline constexpr auto runKey =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";

inline bool startup() {
  DWORD type = 0;
  return RegGetValueW(HKEY_CURRENT_USER, runKey, L"Snapora", RRF_RT_REG_SZ,
                      &type, nullptr, nullptr) == ERROR_SUCCESS;
}
inline bool setStartup(bool on) {
  if (!on) {
    const auto rc = RegDeleteKeyValueW(HKEY_CURRENT_USER, runKey, L"Snapora");
    return rc == ERROR_SUCCESS || rc == ERROR_FILE_NOT_FOUND;
  }
  wchar_t path[32768];
  const auto n = GetModuleFileNameW(nullptr, path, 32768);
  if (!n || n >= 32768) return false;
  const std::wstring command = std::wstring(L"\"") + path + L"\" --tray";
  return RegSetKeyValueW(
             HKEY_CURRENT_USER, runKey, L"Snapora", REG_SZ, command.c_str(),
             static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}
inline void show() {
  ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window);
}
inline void finish() {
  if (!editing) return;
  editing = false;
  ShowWindow(window, SW_HIDE);
  SetWindowLongPtrW(window, GWL_STYLE,
                    style & ~static_cast<LONG_PTR>(WS_VISIBLE));
  SetWindowPos(window, HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_FRAMECHANGED | SWP_NOACTIVATE);
  if (!visible && tray) placement.showCmd = SW_HIDE;
  SetWindowPlacement(window, &placement);
  if (visible || !tray) show();
}
inline BOOL CALLBACK monitor(HMONITOR, HDC, LPRECT r, LPARAM data) {
  auto& list = *reinterpret_cast<List*>(data);
  list.emplace_back(List{V(int(r->left)), V(int(r->top)), V(int(r->right)),
                         V(int(r->bottom))});
  return TRUE;
}
inline BITMAPINFO info(int w, int h) {
  BITMAPINFO bmp{};
  bmp.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmp.bmiHeader.biWidth = w;
  bmp.bmiHeader.biHeight = -h;
  bmp.bmiHeader.biPlanes = 1;
  bmp.bmiHeader.biBitCount = 32;
  bmp.bmiHeader.biCompression = BI_RGB;
  return bmp;
}
inline void capture(Reply& result) {
  const int x = GetSystemMetrics(SM_XVIRTUALSCREEN),
            y = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int w = GetSystemMetrics(SM_CXVIRTUALSCREEN),
            h = GetSystemMetrics(SM_CYVIRTUALSCREEN);
  if (!editing || w <= 0 || h <= 0 || int64_t(w) * h > 100000000) {
    result.Error("size");
    return;
  }
  DwmFlush();
  HDC src = GetDC(nullptr), target = CreateCompatibleDC(src);
  BITMAPINFO bmp = info(w, h);
  void* pixels = nullptr;
  HBITMAP bitmap =
      CreateDIBSection(src, &bmp, DIB_RGB_COLORS, &pixels, nullptr, 0);
  HGDIOBJ old = bitmap ? SelectObject(target, bitmap) : nullptr;
  Bytes data;
  if (old && BitBlt(target, 0, 0, w, h, src, x, y, SRCCOPY | CAPTUREBLT)) {
    GdiFlush();
    const auto* start = static_cast<uint8_t*>(pixels);
    data.assign(start, start + size_t(w) * h * 4);
    for (size_t i = 3; i < data.size(); i += 4) data[i] = 255;
  }
  if (old) SelectObject(target, old);
  if (bitmap) DeleteObject(bitmap);
  DeleteDC(target);
  ReleaseDC(nullptr, src);
  if (data.empty()) {
    result.Error("capture");
    return;
  }
  List monitors;
  EnumDisplayMonitors(nullptr, nullptr, monitor,
                      reinterpret_cast<LPARAM>(&monitors));
  if (monitors.empty())
    monitors.emplace_back(List{V(x), V(y), V(x + w), V(y + h)});
  SetWindowLongPtrW(window, GWL_STYLE, WS_POPUP | WS_CLIPCHILDREN);
  SetWindowPos(window, HWND_TOPMOST, x, y, w, h,
               SWP_FRAMECHANGED | SWP_NOACTIVATE);
  List frame{V(w), V(h), V(x), V(y), V(monitors)};
  frame.emplace_back(std::move(data));
  result.Success(V(std::move(frame)));
}
inline bool copyImage(const List& args) {
  const int w = std::get<int>(args[0]), h = std::get<int>(args[1]);
  const auto& bytes = std::get<Bytes>(args[2]);
  if (w <= 0 || h <= 0 || bytes.size() != size_t(w) * h * 4) return false;
  auto header = info(w, h).bmiHeader;
  auto mem = GlobalAlloc(GMEM_MOVEABLE, sizeof(header) + bytes.size());
  if (!mem) return false;
  auto p = static_cast<uint8_t*>(GlobalLock(mem));
  if (!p) {
    GlobalFree(mem);
    return false;
  }
  memcpy(p, &header, sizeof(header));
  p += sizeof(header);
  for (size_t i = 0; i < bytes.size(); i += 4) {
    p[i] = bytes[i + 2];
    p[i + 1] = bytes[i + 1];
    p[i + 2] = bytes[i];
    p[i + 3] = 255;
  }
  GlobalUnlock(mem);
  if (OpenClipboard(window)) {
    if (EmptyClipboard() && SetClipboardData(CF_DIB, mem)) mem = nullptr;
    CloseClipboard();
  }
  if (mem) GlobalFree(mem);
  return !mem;
}
inline void attach(HWND hwnd, flutter::BinaryMessenger* messenger) {
  window = hwnd;
  icon.cbSize = sizeof(icon);
  icon.hWnd = window;
  icon.uID = 1;
  icon.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  icon.uCallbackMessage = notify;
  icon.hIcon =
      LoadIconW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon.szTip, L"Snapora");
  tray = Shell_NotifyIconW(NIM_ADD, &icon) != FALSE;
  hot = RegisterHotKey(window, 1, MOD_NOREPEAT, VK_SNAPSHOT) != FALSE;
  backup =
      !hot && RegisterHotKey(window, 2, MOD_CONTROL | MOD_SHIFT | MOD_NOREPEAT,
                             '4') != FALSE;
  channel =
      std::make_unique<Channel>(messenger, "snapora/windows",
                                &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(
      [](const flutter::MethodCall<V>& call, std::unique_ptr<Reply> result) {
        const auto& name = call.method_name();
        if (name == "ready") {
          result->Success(V(List{V(hot), V(backup), V(startup())}));
          return;
        } else if (name == "startup") {
          result->Success(V(setStartup(std::get<bool>(*call.arguments()))));
          return;
        } else if (name == "prepare") {
          if (editing) {
            result->Error("busy");
            return;
          }
          placement.length = sizeof(placement);
          GetWindowPlacement(window, &placement);
          visible = IsWindowVisible(window) && !IsIconic(window);
          style = GetWindowLongPtrW(window, GWL_STYLE);
          editing = true;
          ShowWindow(window, SW_HIDE);
        } else if (name == "capture") {
          capture(*result);
          return;
        } else if (name == "present") {
          show();
        } else if (name == "finish") {
          finish();
        } else if (name == "clipboard") {
          result->Success(V(copyImage(std::get<List>(*call.arguments()))));
          return;
        } else if (name == "quit") {
          PostMessage(window, WM_APP + 48, 0, 0);
        } else {
          result->NotImplemented();
          return;
        }
        result->Success();
      });
}
inline void detach() {
  if (!channel) return;
  if (hot) UnregisterHotKey(window, 1);
  if (backup) UnregisterHotKey(window, 2);
  Shell_NotifyIconW(NIM_DELETE, &icon);
  channel.reset();
}
inline bool handle(UINT msg, WPARAM id, LPARAM data) {
  if (!channel) return false;
  if (msg == restart) {
    tray = Shell_NotifyIconW(NIM_ADD, &icon) != FALSE;
    if (!tray) show();
    return true;
  }
  if (msg == WM_APP + 48) {
    DestroyWindow(window);
    return true;
  }
  if (msg == WM_CLOSE) {
    if (editing)
      channel->InvokeMethod("cancel", nullptr);
    else if (tray)
      ShowWindow(window, SW_HIDE);
    else
      return false;
    return true;
  }
  if (msg == WM_HOTKEY && (id == 1 || id == 2)) {
    if (!editing) channel->InvokeMethod("snap", nullptr);
    return true;
  }
  if (msg == notify) {
    if (data == WM_LBUTTONUP && !editing) {
      channel->InvokeMethod("snap", nullptr);
    } else if (data == WM_RBUTTONUP) {
      channel->InvokeMethod("settings", nullptr);
      show();
    }
    return true;
  }
  return false;
}
}  // namespace desktop
