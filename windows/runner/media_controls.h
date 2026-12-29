#ifndef RUNNER_MEDIA_CONTROLS_H_
#define RUNNER_MEDIA_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Shows the song in Windows' own media panel and passes on the keyboard's media keys.
class MediaControls {
 public:
  // Sent to the window when a media key is pressed, as Windows reports it on another thread.
  static constexpr UINT kButtonMessage = WM_APP + 17;

  MediaControls(flutter::BinaryMessenger* messenger, HWND window);
  ~MediaControls();

  void OnButtonMessage(WPARAM button);

 private:
  struct Impl;
  void Update(const flutter::EncodableMap& song);

  std::unique_ptr<Impl> impl_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_MEDIA_CONTROLS_H_
