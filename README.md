# chrome-extensions

Nix flake (flake-parts) with Chrome extensions.

## Packages

- `youtube-dlp` — unpacked YouTube download extension
- `youtube-dlp-zip` — zip build
- `youtube-dlp-native-host` — native host wrapper (`yt-dlp` + `ffmpeg` + `ruby`)
- `youtube-dlp-host-manifest` — Chrome native messaging host manifest JSON
- `click-to-component` — unpacked Click to Component extension
- `click-to-component-zip` — zip build
- `test-browser` — browser.nix Chromium test launcher

## Use in a Chrome config

Load the unpacked extension(s) with `--load-extension`:

```nix
programs.google-chrome = {
  enable = true;
  commandLineArgs = [
    "--load-extension=${chrome-extensions.packages.${pkgs.system}.youtube-dlp}"
  ];
};
```

For `youtube-dlp`, also install the native messaging host manifest (Chrome looks in `~/.config/google-chrome/NativeMessagingHosts/`):

```nix
home.file.".config/google-chrome/NativeMessagingHosts/com.nathan.youtube_dlp.json".source =
  chrome-extensions.packages.${pkgs.system}.youtube-dlp-host-manifest;
```

`youtube-dlp` extension ID is fixed to `hajeoglhfojddkblejkbfhmnehnonapp` (manifest key), which matches the host manifest `allowed_origins`.

## Test

```sh
nix run .#test-browser
```
