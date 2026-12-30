{ inputs, self, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      inherit (pkgs) lib;

      clickToComponentManifest = lib.importJSON ./click-to-component/manifest.json;
      clickToComponentSrc = lib.fileset.toSource {
        root = ./click-to-component;
        fileset = lib.fileset.unions [
          ./click-to-component/build.js
          ./click-to-component/content.css
          ./click-to-component/content.js
          ./click-to-component/icons/16.png
          ./click-to-component/icons/32.png
          ./click-to-component/icons/48.png
          ./click-to-component/icons/128.png
          ./click-to-component/injected.js
          ./click-to-component/manifest.json
          ./click-to-component/package-lock.json
          ./click-to-component/package.json
          ./click-to-component/popup.html
          ./click-to-component/popup.js
          ./click-to-component/src/background.js
        ];
      };
      click-to-component = pkgs.buildNpmPackage {
        pname = "click-to-component-chrome-extension";
        version = clickToComponentManifest.version;
        src = clickToComponentSrc;
        npmDepsHash = "sha256-+I6wK7lYAHpZ5ECbrOgWuPrjkxuUSgsryuodJdqaVKQ=";

        installPhase = ''
          runHook preInstall
          mkdir -p $out/icons
          install -m644 manifest.json background.js content.js content.css injected.js popup.html popup.js $out/
          install -m644 icons/16.png icons/32.png icons/48.png icons/128.png $out/icons/
          runHook postInstall
        '';

        meta = {
          description = clickToComponentManifest.description;
          platforms = lib.platforms.all;
        };
      };
      click-to-component-zip = pkgs.runCommand "click-to-component-extension-${clickToComponentManifest.version}.zip" { } ''
        cd ${click-to-component}
        ${pkgs.zip}/bin/zip -r $out *
        ${pkgs.strip-nondeterminism}/bin/strip-nondeterminism --type zip $out
      '';

      youtubeDlpManifest = lib.importJSON ./youtube-dlp/extension/manifest.json;
      youtube-dlp = pkgs.runCommand "youtube-dlp-chrome-extension-${youtubeDlpManifest.version}" { } ''
        mkdir -p $out
        install -m644 ${./youtube-dlp/extension/manifest.json} $out/manifest.json
        install -m644 ${./youtube-dlp/extension/background.js} $out/background.js
        install -m644 ${./youtube-dlp/extension/content.js} $out/content.js
      '';
      youtube-dlp-zip = pkgs.runCommand "youtube-dlp-chrome-extension-${youtubeDlpManifest.version}.zip" { } ''
        cd ${youtube-dlp}
        ${pkgs.zip}/bin/zip -r $out *
        ${pkgs.strip-nondeterminism}/bin/strip-nondeterminism --type zip $out
      '';

      hostName = "com.nathan.youtube_dlp";
      extensionId = "hajeoglhfojddkblejkbfhmnehnonapp";
      youtube-dlp-native-host = pkgs.writeShellApplication {
        name = "youtube-dlp-native-host";
        runtimeInputs = [
          pkgs.yt-dlp
          pkgs.ffmpeg
          pkgs.ruby
        ];
        text = ''
          exec ruby ${./youtube-dlp/native_host.rb} "$@"
        '';
      };
      youtube-dlp-host-manifest = pkgs.writeText "${hostName}.json" (builtins.toJSON {
        name = hostName;
        description = "Run yt-dlp downloads for the YouTube yt-dlp extension";
        type = "stdio";
        path = lib.getExe youtube-dlp-native-host;
        allowed_origins = [ "chrome-extension://${extensionId}/" ];
      });

      browser = inputs.browser-nix.packages.${pkgs.stdenv.hostPlatform.system}.browser;
      browserClickToComponent = browser.passthru.clickToComponent;

      test-browser = pkgs.writeShellApplication {
        name = "test-browser";
        runtimeInputs = [ browser ];
        text = ''
          profile="''${BROWSER_PROFILE:-$PWD/.browser-profile}"
          mkdir -p "$profile/NativeMessagingHosts" "$profile/External Extensions"
          ln -sfn ${youtube-dlp-host-manifest} "$profile/NativeMessagingHosts/${hostName}.json"
          export BROWSER_PROFILE="$profile"
          exec browser --load-extension=${browserClickToComponent},${youtube-dlp} "$@"
        '';
      };
    in
    {
      packages = {
        inherit
          click-to-component
          click-to-component-zip
          test-browser
          youtube-dlp
          youtube-dlp-zip
          youtube-dlp-native-host
          youtube-dlp-host-manifest;
        default = test-browser;
      };

      apps.default = {
        type = "app";
        program = "${test-browser}/bin/test-browser";
      };

      formatter = pkgs.nixfmt;
    };
}
