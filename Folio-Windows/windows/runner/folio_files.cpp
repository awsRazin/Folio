#include "folio_files.h"

#include <commdlg.h>
#include <shlobj.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>
#include <filesystem>
#include <fstream>
#include <algorithm>
#include <stdexcept>

namespace {
namespace fs = std::filesystem;
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Result = std::unique_ptr<flutter::MethodResult<Value>>;
using namespace winrt::Windows::Data::Pdf;
using namespace winrt::Windows::Storage::Streams;

fs::path Library() {
  PWSTR folder = nullptr;
  winrt::check_hresult(SHGetKnownFolderPath(FOLDERID_LocalAppData, KF_FLAG_CREATE, nullptr, &folder));
  fs::path root(folder);
  CoTaskMemFree(folder);
  root /= L"Folio";
  fs::create_directories(root);
  return root;
}

fs::path UniqueFile(const wchar_t* extension) {
  GUID guid{};
  winrt::check_hresult(CoCreateGuid(&guid));
  wchar_t id[40]{};
  StringFromGUID2(guid, id, 40);
  return Library() / (std::wstring(id) + extension);
}

std::string Arg(const Map& args, const char* key) {
  return std::get<std::string>(args.at(Value(key)));
}

fs::path Dialog(HWND owner, const Map& args, bool save) {
  const auto type = Arg(args, "type");
  wchar_t path[32768]{};
  if (save) {
    const auto title = winrt::to_hstring(Arg(args, "title"));
    wcsncpy_s(path, title.c_str(), _TRUNCATE);
  }
  OPENFILENAMEW ofn{};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFile = path;
  ofn.nMaxFile = 32768;
  if (type == "application/pdf") {
    ofn.lpstrFilter = L"PDF documents\0*.pdf\0";
    ofn.lpstrDefExt = L"pdf";
  } else if (type == "text/plain") {
    ofn.lpstrFilter = L"Plain text\0*.txt\0";
    ofn.lpstrDefExt = L"txt";
  } else if (type == "application/rtf") {
    ofn.lpstrFilter = L"Rich text\0*.rtf\0";
    ofn.lpstrDefExt = L"rtf";
  } else {
    ofn.lpstrFilter = L"Pictures\0*.png;*.jpg;*.jpeg;*.bmp;*.webp;*.gif\0";
  }
  ofn.Flags = OFN_EXPLORER | OFN_NOCHANGEDIR | OFN_PATHMUSTEXIST |
              (save ? OFN_OVERWRITEPROMPT : OFN_FILEMUSTEXIST);
  if (save ? GetSaveFileNameW(&ofn) : GetOpenFileNameW(&ofn)) return path;
  if (CommDlgExtendedError()) throw std::runtime_error("Cannot open the file dialog.");
  return {};
}

Value Paste(HWND owner) {
  if (!OpenClipboard(owner)) return {};
  struct ClipboardGuard { ~ClipboardGuard() { CloseClipboard(); } } guard;
  std::vector<uint8_t> bytes;
  if (HANDLE png = GetClipboardData(RegisterClipboardFormatW(L"PNG"))) {
    const auto size = GlobalSize(png);
    bytes.resize(size);
    if (auto ptr = GlobalLock(png)) {
      memcpy(bytes.data(), ptr, size);
      GlobalUnlock(png);
    } else {
      bytes.clear();
    }
  }
  if (bytes.empty()) {
    auto bitmap = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP));
    BITMAP source{};
    if (!bitmap || !GetObjectW(bitmap, sizeof(source), &source)) return {};
    const auto w = source.bmWidth, h = source.bmHeight;
    if (w <= 0 || h <= 0 || int64_t(w)*h > 64000000) return {};
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth = w;
    info.bmiHeader.biHeight = h;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    BITMAPFILEHEADER header{};
    header.bfType = 0x4d42;
    header.bfOffBits = sizeof(header) + sizeof(BITMAPINFOHEADER);
    header.bfSize = header.bfOffBits + 4*w*h;
    bytes.resize(header.bfSize);
    HDC dc = GetDC(owner);
    int rows = GetDIBits(dc, bitmap, 0, h, bytes.data()+header.bfOffBits, &info, DIB_RGB_COLORS);
    ReleaseDC(owner, dc);
    if (rows != h) return {};
    memcpy(bytes.data(), &header, sizeof(header));
    memcpy(bytes.data()+sizeof(header), &info.bmiHeader, sizeof(info.bmiHeader));
  }
  const auto dest = UniqueFile(L".img");
  std::ofstream out(dest, std::ios::binary);
  out.exceptions(std::ios::failbit | std::ios::badbit);
  out.write(reinterpret_cast<const char*>(bytes.data()), bytes.size());
  out.close();
  return Value(Map{{Value("name"), Value(dest.filename().string())}});
}

PdfDocument OpenPdf(const fs::path& path) {
  auto file = winrt::Windows::Storage::StorageFile::GetFileFromPathAsync(path.wstring()).get();
  return PdfDocument::LoadFromFileAsync(file).get();
}

Value Import(const fs::path& source) {
  const auto ext = source.extension().wstring();
  bool pdf = !_wcsicmp(ext.c_str(), L".pdf");
  if (!pdf) {
    bool picture = false;
    for (auto candidate : {L".jpg", L".jpeg", L".png", L".webp", L".gif", L".bmp"}) {
      if (!_wcsicmp(ext.c_str(), candidate)) picture = true;
    }
    if (!picture) throw std::runtime_error("Choose a picture or PDF.");
  }
  const auto path = UniqueFile(pdf ? L".pdf" : L".img");
  fs::copy_file(source, path);
  try {
    Map data{{Value("name"), Value(path.filename().string())},
             {Value("title"), Value(winrt::to_string(source.filename().wstring()))}};
    if (pdf) {
      auto doc = OpenPdf(path);
      flutter::EncodableList ratios;
      for (uint32_t i=0; i<doc.PageCount(); ++i) {
        auto page = doc.GetPage(i);
        auto size = page.Size();
        page.Close();
        if (size.Width <= 0 || size.Height <= 0) throw std::runtime_error("Invalid page.");
        ratios.emplace_back(double(size.Height)/size.Width);
      }
      if (ratios.empty()) throw std::runtime_error("Empty PDF.");
      data.emplace(Value("ratios"), Value(ratios));
    }
    return Value(data);
  } catch (...) {
    std::error_code ec;
    fs::remove(path, ec);
    throw;
  }
}

Value Render(const Map& args) {
  const fs::path name(Arg(args,"name"));
  if (name != name.filename() || name.extension() != ".pdf") throw std::runtime_error("Invalid PDF name.");
  auto doc = OpenPdf(Library() / name);
  auto page = doc.GetPage(std::get<int32_t>(args.at(Value("page"))));
  const auto size = page.Size();
  InMemoryRandomAccessStream stream;
  PdfPageRenderOptions options;
  const double scale = 2400.0 / std::max(size.Width, size.Height);
  options.DestinationWidth(std::max(1u, static_cast<uint32_t>(size.Width * scale)));
  options.DestinationHeight(std::max(1u, static_cast<uint32_t>(size.Height * scale)));
  page.RenderToStreamAsync(stream, options).get();
  page.Close();
  DataReader reader(stream.GetInputStreamAt(0));
  auto count = static_cast<uint32_t>(stream.Size());
  std::vector<uint8_t> bytes(reader.LoadAsync(count).get());
  reader.ReadBytes(winrt::array_view<uint8_t>(bytes));
  return Value(bytes);
}

// WinRT blocking waits belong on a worker. Flutter replies belong on the UI thread.
winrt::fire_and_forget Process(std::string method, Map args, fs::path path, Result result) {
  winrt::apartment_context ui;
  co_await winrt::resume_background();
  Value value;
  std::string error;
  try {
    if (method == "render") {
      value = Render(args);
    } else if (method == "save") {
      fs::copy_file(winrt::to_hstring(Arg(args,"path")).c_str(), path, fs::copy_options::overwrite_existing);
      value = Value(true);
    } else {
      value = Import(path);
    }
  } catch (const winrt::hresult_error& e) {
    error = winrt::to_string(e.message());
    if (error.empty()) error = "Unable to open the document.";
  } catch (const std::exception& e) {
    error = e.what();
  }
  co_await ui;
  if (error.empty()) result->Success(value);
  else result->Error("files", error);
}
}  // namespace

std::unique_ptr<FileChannel> RegisterFiles(flutter::BinaryMessenger* messenger, HWND owner) {
  auto channel = std::make_unique<FileChannel>(messenger, "folio/files",
      &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler([owner](const flutter::MethodCall<Value>& call, Result result) {
    try {
      const auto& method = call.method_name();
      if (method == "root") {
        result->Success(Value(winrt::to_string(Library().wstring())));
      } else if (method == "paste") {
        result->Success(Paste(owner));
      } else if (method == "pick" || method == "save" || method == "render" || method == "import") {
        auto args = std::get<Map>(*call.arguments());
        fs::path path;
        if (method == "import") {
          path = winrt::to_hstring(Arg(args,"path")).c_str();
        } else if (method != "render") {
          path = Dialog(owner, args, method == "save");
          if (path.empty()) { result->Success(); return; }
        }
        Process(method, std::move(args), path, std::move(result));
      } else {
        result->NotImplemented();
      }
    } catch (...) {
      if (result) result->Error("files", "Cannot access files on this PC.");
    }
  });
  DragAcceptFiles(owner, TRUE);
  return channel;
}

void ReceiveDrop(FileChannel& channel, WPARAM drop) {
  auto handle = reinterpret_cast<HDROP>(drop);
  wchar_t path[32768]{};
  const auto count = DragQueryFileW(handle, 0, path, 32768);
  DragFinish(handle);
  if (count) channel.InvokeMethod("drop", std::make_unique<Value>(winrt::to_string(path)));
}
