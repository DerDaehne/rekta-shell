{
  runCommand,
  nodejs,
  imagemagick,
  dist,
  font,
}:

# The Plymouth themes rekta and rekta-light, written from Rekta Design's tokens and its Figtree Light; plymouth/ holds the
# same files checked in, and tokens-drift fails when they differ.
runCommand "rekta-plymouth-themes"
  {
    nativeBuildInputs = [
      nodejs
      imagemagick
    ];
  }
  ''
    node ${../scripts/generate-plymouth.mjs} ${dist} ${font} ${../plymouth/rekta.script.in} $out
  ''
