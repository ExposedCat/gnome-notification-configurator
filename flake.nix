{
  description = "Precisely configure GNOME notifications via single lightweight extension";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    systems.url = "github:nix-systems/default-linux";
  };

  outputs =
    {
      self,
      nixpkgs,
      systems,
      ...
    }:
    let
      eachSystem = nixpkgs.lib.genAttrs (import systems);
    in
    {
      packages = eachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          inherit (pkgs) lib;
          packageJson = lib.importJSON ./package.json;
          metadata = lib.importJSON ./metadata.json;
          uuid = metadata.uuid;

          notification-configurator = pkgs.buildNpmPackage {
            pname = "gnome-notification-configurator";
            inherit (packageJson) version;

            src = lib.fileset.toSource {
              root = ./.;
              fileset = lib.fileset.unions [
                ./package.json
                ./package-lock.json
                ./tsconfig.json
                ./metadata.json
                ./src
                ./schemas
                ./po
              ];
            };

            npmDeps = pkgs.importNpmLock {
              npmRoot = lib.fileset.toSource {
                root = ./.;
                fileset = lib.fileset.unions [
                  ./package.json
                  ./package-lock.json
                ];
              };
            };
            npmConfigHook = pkgs.importNpmLock.npmConfigHook;
            npmFlags = [ "--ignore-scripts" ];

            nativeBuildInputs = with pkgs; [
              glib
              gettext
            ];

            buildPhase = ''
              runHook preBuild

              ./node_modules/.bin/tsc
              cp -r metadata.json schemas dist
              glib-compile-schemas ./dist/schemas

              for po in po/*.po; do
                [ -f "$po" ] || continue
                lang="''${po##*/}"
                lang="''${lang%.po}"
                mkdir -p "./dist/locale/$lang/LC_MESSAGES"
                msgfmt "$po" -o "./dist/locale/$lang/LC_MESSAGES/${uuid}.mo"
              done

              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall

              dir="$out/share/gnome-shell/extensions/${uuid}"
              mkdir -p "$dir"
              cp -r dist/. "$dir/"

              runHook postInstall
            '';

            passthru.extensionUuid = uuid;

            meta = {
              description = "Advanced GNOME notification configurator extension";
              homepage = "https://github.com/ExposedCat/gnome-notification-configurator";
              license = lib.licenses.gpl3Plus;
              platforms = lib.platforms.linux;
            };
          };
        in
        {
          inherit notification-configurator;
          default = notification-configurator;
        }
      );

      checks = eachSystem (system: {
        inherit (self.packages.${system}) notification-configurator;
      });

      formatter = eachSystem (system: nixpkgs.legacyPackages.${system}.nixfmt);

      devShells = eachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              nodejs
              glib
              gettext
              gjs
              zip
              unzip
            ];
          };
        }
      );
    };
}
