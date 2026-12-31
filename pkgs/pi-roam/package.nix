{
  buildNpmPackage,
  lib,
  makeWrapper,
  nodejs_26,
}:

# Pi Roam, Earendil's app on Pi Durable: the server and its command, `pi-roam`, from npm.
# It isn't in nixpkgs. package.json here only names it, for package-lock.json to pin what it
# runs on. Its version is the one `pier roam` was built for (pier's package.json,
# `@earendil-works/pi-roam`): bump the two together (modules/pi/UPDATING.md).
let
  manifest = lib.importJSON ./package.json;
in
buildNpmPackage {
  pname = "pi-roam";
  version = manifest.dependencies."@earendil-works/pi-roam";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./package.json
      ./package-lock.json
    ];
  };

  npmDepsHash = "sha256-9WGbHZ4nXK1SvFoo8VYnyj5sD+YPHP/TYx+decvJ44g=";
  # It needs none of its dependencies' install scripts, nor a build: npm has it compiled.
  npmFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;

  # It needs 26.15.1 or newer, and starts its workers with the node that runs it.
  nodejs = nodejs_26;
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/pi-roam
    cp -r node_modules $out/lib/pi-roam/
    makeWrapper ${lib.getExe nodejs_26} $out/bin/pi-roam \
      --add-flags $out/lib/pi-roam/node_modules/@earendil-works/pi-roam/dist/pi-roam.js
    runHook postInstall
  '';

  meta = {
    description = "Pi Roam: one Pi per person, served to a browser from your own machine";
    homepage = "https://github.com/earendil-works/pi/tree/main/apps/roam";
    license = lib.licenses.mit;
    mainProgram = "pi-roam";
  };
}
