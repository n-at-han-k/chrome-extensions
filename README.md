# chrome-extensions

Flake-parts repo for Chrome extensions.

- `youtube-dlp/` — YouTube download extension + native host (`com.nathan.youtube_dlp`)
- `click-to-component/` — Click to Component extension

## Test

```sh
nix run .#test-browser
# or
./bin/test-browser
```
