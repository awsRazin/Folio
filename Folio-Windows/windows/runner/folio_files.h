#pragma once
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

using FileChannel = flutter::MethodChannel<flutter::EncodableValue>;
std::unique_ptr<FileChannel> RegisterFiles(flutter::BinaryMessenger* messenger, HWND owner);
void ReceiveDrop(FileChannel& channel, WPARAM drop);
void CloseFiles(HWND owner);\n