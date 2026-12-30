# chrome-extensions

Nix flake (flake-parts) with Chrome extensions.

## Extensions

- `youtube-dlp/` — YouTube download extension (`com.nathan.youtube_dlp`, ID `hajeoglhfojddkblejkbfhmnehnonapp`)
- `click-to-component/` — Click to Component extension

## Chrome config (home-manager)

```nix
{
  config,
  pkgs,
  lib,
  ...
}:

let
  repoDir = "${config.home.homeDirectory}/src/chrome-extensions";
  extensionDir = "${repoDir}/youtube-dlp/extension";
  hostName = "com.nathan.youtube_dlp";
  extensionId = "hajeoglhfojddkblejkbfhmnehnonapp";

  nativeHost = pkgs.writeShellApplication {
    name = "youtube-dlp-native-host";
    runtimeInputs = [ pkgs.yt-dlp pkgs.ffmpeg ];
    text = ''
      exec ${lib.getExe pkgs.ruby} ${repoDir}/youtube-dlp/native_host.rb "$@"
    '';
  };
in
{
  programs.google-chrome = {
    enable = true;
    package = pkgs.google-chrome;
    commandLineArgs = [ "--load-extension=${extensionDir}" ];
  };

  home.file.".config/google-chrome/NativeMessagingHosts/${hostName}.json".text = builtins.toJSON {
    name = hostName;
    description = "Run yt-dlp downloads for the YouTube yt-dlp extension";
    type = "stdio";
    path = lib.getExe nativeHost;
    allowed_origins = [ "chrome-extension://${extensionId}/" ];
  };
}
```

## Test

```sh
nix run .#test-browser
```
