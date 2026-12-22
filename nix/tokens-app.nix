{
  writeShellApplication,
  nodejs,
  dist,
  plymouth-themes,
  sounds,
}:

# Regenerates the checked-in token module, the Plymouth themes and the sound theme from the pinned Rekta Design.
writeShellApplication {
  name = "rekta-tokens";
  runtimeInputs = [ nodejs ];
  text = ''
    if [ ! -f flake.nix ] || [ ! -d shell/Rekta ]; then
      echo "rekta-tokens: run it from the repository root" >&2
      exit 2
    fi
    node scripts/generate-tokens.mjs ${dist} shell
    for theme in rekta rekta-light; do
      rm -rf "plymouth/$theme"
      cp -r ${plymouth-themes}/"$theme" "plymouth/$theme"
      chmod -R u+w "plymouth/$theme"
    done
    rm -rf sounds/rekta
    cp -r ${sounds} sounds/rekta
    chmod -R u+w sounds/rekta
  '';
}
