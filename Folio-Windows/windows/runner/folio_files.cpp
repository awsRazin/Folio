#include "folio_files.h"

#include <commdlg.h>
#include <shlobj.h>
#include <winrt/base.h>
#include <fpdfview.h>
#include <cpp/fpdf_scopers.h>
#include <mutex>
#include <future>
#include <list>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <algorithm>
#include <stdexcept>

namespace {
namespace fs = std::filesystem;
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Result = std::unique_ptr<flutter::MethodResult<Value>>;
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

// PDFium is single threaded. The file bytes must outlive the document.
std::mutex pdf_lock;
struct Pdf {
  std::unique_lock<std::mutex> lock{pdf_lock};
  std::vector<uint8_t> bytes;
  ScopedFPDFDocument doc;
  explicit Pdf(const fs::path& path) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    file.exceptions(std::ios::failbit | std::ios::badbit);
    const auto length = static_cast<std::streamsize>(file.tellg());
    if (length <= 0) throw std::runtime_error("Empty PDF.");
    bytes.resize(static_cast<size_t>(length));
    file.seekg(0);
    file.read(reinterpret_cast<char*>(bytes.data()), length);
    doc.reset(FPDF_LoadMemDocument64(bytes.data(), bytes.size(), nullptr));
    if (!doc) throw std::runtime_error("Choose a readable, unlocked PDF.");
  }

  FS_SIZEF Size(int index) const {
    FS_SIZEF size{};
    if (!FPDF_GetPageSizeByIndexF(doc.get(), index, &size) ||
        !std::isfinite(size.width) || !std::isfinite(size.height) ||
        size.width <= 0 || size.height <= 0) throw std::runtime_error("Invalid PDF page.");
    return size;
  }
};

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
      Pdf pdf_file(path);
      flutter::EncodableList ratios;
      const int count = FPDF_GetPageCount(pdf_file.doc.get());
      for (int i = 0; i < count; ++i) {
        const auto size = pdf_file.Size(i);
        ratios.emplace_back(double(size.height)/size.width);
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
  Pdf pdf(Library() / name);
  const int index = std::get<int32_t>(args.at(Value("page")));
  auto size = pdf.Size(index);
  ScopedFPDFPage page(FPDF_LoadPage(pdf.doc.get(), index));
  if (!page) throw std::runtime_error("Page unavailable.");
  const double scale = 2400.0 / std::max(size.width, size.height);
  const int width = std::max(1, static_cast<int>(size.width * scale));
  const int height = std::max(1, static_cast<int>(size.height * scale));
  ScopedFPDFBitmap bitmap(FPDFBitmap_Create(width, height, 0));
  if (!bitmap) throw std::runtime_error("Cannot allocate PDF bitmap.");
  FPDFBitmap_FillRect(bitmap.get(), 0, 0, width, height, 0xffffffff);
  FPDF_RenderPageBitmap(bitmap.get(), page.get(), 0, 0, width, height, 0, FPDF_ANNOT);
  BITMAPINFOHEADER info{};
  info.biSize = sizeof(info);
  info.biWidth = width;
  info.biHeight = -height;  // PDFium supplies top-down BGRX rows.
  info.biPlanes = 1;
  info.biBitCount = 32;
  BITMAPFILEHEADER header{};
  header.bfType = 0x4d42;
  header.bfOffBits = sizeof(header) + sizeof(info);
  header.bfSize = header.bfOffBits + 4 * width * height;
  std::vector<uint8_t> bytes(header.bfSize);
  memcpy(bytes.data(), &header, sizeof(header));
  memcpy(bytes.data() + sizeof(header), &info, sizeof(info));
  auto pixels = static_cast<uint8_t*>(FPDFBitmap_GetBuffer(bitmap.get()));
  const int stride = FPDFBitmap_GetStride(bitmap.get());
  for (int y=0; y<height; ++y) {
    memcpy(bytes.data()+header.bfOffBits+y*width*4, pixels+y*stride, width*4);
  }
  return Value(std::move(bytes));
}

struct Job {
  std::future<Value> work;
  Result reply;
};
std::list<Job> pending;
constexpr UINT_PTR file_timer = 0x46A1;

// Keep all channel operations on Flutter's platform thread.
void CALLBACK Collect(HWND hwnd, UINT, UINT_PTR timer, DWORD) {
  for (auto it=pending.begin(); it!=pending.end();) {
    if (it->work.wait_for(std::chrono::seconds(0)) != std::future_status::ready) {
      ++it;
      continue;
    }
    auto job = std::move(*it);
    it = pending.erase(it);
    try {
      job.reply->Success(job.work.get());
    } catch (const std::exception& e) {
      job.reply->Error("files", e.what());
    } catch (...) {
      job.reply->Error("files", "Unable to open the file.");
    }
  }
  if (pending.empty()) KillTimer(hwnd, timer);
}

void Process(HWND owner, std::string method, Map args, fs::path path, Result result) {
  auto work = std::async(std::launch::async, [method, args=std::move(args), path]() {
    if (method == "render") return Render(args);
    if (method == "save") {
      fs::copy_file(winrt::to_hstring(Arg(args,"path")).c_str(), path, fs::copy_options::overwrite_existing);
      return Value(true);
    }
    return Import(path);
  });
  pending.push_back(Job{std::move(work), std::move(result)});
  SetTimer(owner, file_timer, 15, Collect);
}
}  // namespace

std::unique_ptr<FileChannel> RegisterFiles(flutter::BinaryMessenger* messenger, HWND owner) {
  FPDF_InitLibrary();\n  auto channel = std::make_unique<FileChannel>(messenger, "folio/files",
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
        Process(owner, method, std::move(args), path, std::move(result));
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

void CloseFiles(HWND owner) {
  if (owner) KillTimer(owner, file_timer);
  for (auto& job : pending) job.work.wait();
  pending.clear();
  FPDF_DestroyLibrary();
}
