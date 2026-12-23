# Moon maps

`moon_albedo.png` and `moon_height.png` are the moon's face for the sky shader, from NASA's
Scientific Visualization Studio [CGI Moon Kit](https://svs.gsfc.nasa.gov/4720) (Ernie Wright, USRA;
Noah Petro, NASA/GSFC), which NASA releases for free use:

- `moon_albedo.png`, 2048×1024: the kit's 2025 colour map (`lroc_color_2k.jpg`), built from the
  Lunar Reconnaissance Orbiter Camera team's Hapke-normalized WAC mosaic, turned to one channel of
  luminance (sRGB). A 64×226 corner at the far side's north pole, where the capture had a gap, is
  filled from the kit's 2019 map (`lroc_color_poles_1k.jpg`).
- `moon_height.png`, 1024×512: the kit's 8-bit preview of the LOLA laser altimeter's elevation
  (`ldem_3_8bit.jpg`), softened by 0.8 px to take out the JPEG's blocks; 0 to 1 spans about
  20 km, 0.0115 of the moon's radius (the shader's `moon_relief`).

Both are equirectangular, longitude −180° to 180° left to right with 0° (the face toward Earth) in
the middle, north up. They import lossless, with mipmaps, as single-channel L8 textures: about
1.8 MB of download and 3.5 MB of GPU memory together.
