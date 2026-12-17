# Gamefa for iPhone and iPad

Live Persian subtitles (and dub) for GTA VI on PS5 and Xbox, on an iPhone, an iPad or a TV. For members of gamefa.com.

Based on [VI Translator for iPhone and iPad](https://github.com/vi-translator/vi-translator-ios) and its shared core (`core/`,
[vi-translator-client-core](https://github.com/vi-translator/vi-translator-client-core)), with Gamefa's changes. PS Remote Play through
[chiaki-ng](https://github.com/streetpea/chiaki-ng). AGPL-3.0: see LICENSE.

## Build

On a Mac with Xcode 16 or later (`.github/workflows/build.yml` does the same):

```sh
brew install xcodegen cmake ninja protobuf
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
git submodule update --init
native/build-core.sh
native/build-chiaki.sh
xcodegen generate
```

The IPA is unsigned: install it with Sideloadly, AltStore or SideStore, which sign it with your own Apple ID.
