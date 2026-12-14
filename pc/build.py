"""Arma el ejecutable de un solo archivo con PyInstaller."""
import os
import deno
import PyInstaller.__main__

here = os.path.dirname(os.path.abspath(__file__))
args = [os.path.join(here, "mimusica.py"), "--name", "MiMusica", "--onefile", "--noconfirm",
        "--add-binary", deno.find_deno_bin() + os.pathsep + ".",
        "--collect-all", "yt_dlp_ejs", "--collect-all", "imageio_ffmpeg"]
if os.name == "nt":
    args.append("--windowed")
PyInstaller.__main__.run(args)
