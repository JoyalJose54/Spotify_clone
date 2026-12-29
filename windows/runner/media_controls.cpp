#include "media_controls.h"

#include <flutter/standard_method_codec.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

#include <string>

namespace media = winrt::Windows::Media;

struct MediaControls::Impl {
  media::SystemMediaTransportControls controls{nullptr};
  winrt::event_token token{};
};

namespace {

std::string Text(const flutter::EncodableMap& map, const char* name) {
  auto it = map.find(flutter::EncodableValue(name));
  if (it == map.end()) return "";
  const auto* value = std::get_if<std::string>(&it->second);
  return value ? *value : "";
}

bool Flag(const flutter::EncodableMap& map, const char* name) {
  auto it = map.find(flutter::EncodableValue(name));
  if (it == map.end()) return false;
  const auto* value = std::get_if<bool>(&it->second);
  return value && *value;
}

}  // namespace

MediaControls::MediaControls(flutter::BinaryMessenger* messenger, HWND window)
    : impl_(std::make_unique<Impl>()) {
  try {
    auto interop = winrt::get_activation_factory<media::SystemMediaTransportControls,
                                                 ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(
        window, winrt::guid_of<media::SystemMediaTransportControls>(), winrt::put_abi(impl_->controls)));
    impl_->controls.IsEnabled(false);
    impl_->controls.IsPlayEnabled(true);
    impl_->controls.IsPauseEnabled(true);
    impl_->controls.IsNextEnabled(true);
    impl_->controls.IsPreviousEnabled(true);
    impl_->token = impl_->controls.ButtonPressed(
        [window](const auto&, const media::SystemMediaTransportControlsButtonPressedEventArgs& args) {
          PostMessage(window, kButtonMessage, static_cast<WPARAM>(args.Button()), 0);
        });
  } catch (const winrt::hresult_error&) {
    // The app still works without media keys
    impl_->controls = nullptr;
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "spotify/media_controls", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* song = std::get_if<flutter::EncodableMap>(call.arguments());
    if (call.method_name() != "update" || !song) {
      result->NotImplemented();
      return;
    }
    Update(*song);
    result->Success();
  });
}

MediaControls::~MediaControls() {
  if (impl_->controls) {
    try {
      impl_->controls.ButtonPressed(impl_->token);
      impl_->controls.IsEnabled(false);
    } catch (const winrt::hresult_error&) {
    }
  }
}

void MediaControls::Update(const flutter::EncodableMap& song) {
  if (!impl_->controls) return;
  try {
    impl_->controls.IsEnabled(true);
    impl_->controls.PlaybackStatus(Flag(song, "playing") ? media::MediaPlaybackStatus::Playing
                                                         : media::MediaPlaybackStatus::Paused);
    auto updater = impl_->controls.DisplayUpdater();
    updater.Type(media::MediaPlaybackType::Music);
    updater.MusicProperties().Title(winrt::to_hstring(Text(song, "title")));
    updater.MusicProperties().Artist(winrt::to_hstring(Text(song, "artist")));
    const std::string image = Text(song, "image");
    if (image.rfind("https://", 0) == 0) {
      updater.Thumbnail(winrt::Windows::Storage::Streams::RandomAccessStreamReference::CreateFromUri(
          winrt::Windows::Foundation::Uri(winrt::to_hstring(image))));
    } else {
      updater.Thumbnail(nullptr);
    }
    updater.Update();
  } catch (const winrt::hresult_error&) {
  }
}

void MediaControls::OnButtonMessage(WPARAM button) {
  const char* name = nullptr;
  switch (static_cast<media::SystemMediaTransportControlsButton>(button)) {
    case media::SystemMediaTransportControlsButton::Play:
      name = "play";
      break;
    case media::SystemMediaTransportControlsButton::Pause:
      name = "pause";
      break;
    case media::SystemMediaTransportControlsButton::Next:
      name = "next";
      break;
    case media::SystemMediaTransportControlsButton::Previous:
      name = "previous";
      break;
    default:
      return;
  }
  channel_->InvokeMethod(name, nullptr);
}
