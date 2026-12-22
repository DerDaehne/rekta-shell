{
  runCommand,
  nodejs,
  dist,
}:

# The sound theme rekta, written from Rekta Design's recipe; sounds/rekta holds the same files checked in, and tokens-drift
# fails when they differ.
runCommand "rekta-sounds" { nativeBuildInputs = [ nodejs ]; } ''
  node ${../scripts/generate-sounds.mjs} ${dist} $out
''
