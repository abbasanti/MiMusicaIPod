"""Mi Música para la compu: descarga canciones y se las pasa al iPod por wifi."""
import json, os, queue, random, re, shutil, socket, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

PORT = 8765
base = os.environ.get("APPDATA") or os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
DATA = Path(base) / "MiMusica"


def is_youtube(url):
    u = urlparse(url)
    host = u.hostname or ""
    return u.scheme in ("http", "https") and (host in ("youtu.be", "youtube.com") or host.endswith(".youtube.com"))


def names(info):
    """Devuelve (canción, artista) con los datos de YouTube o a partir del título."""
    title, track, artist = (str(info.get(k) or "").strip() for k in ("title", "track", "artist"))
    if track and artist:
        return track, artist
    parts = re.split(r" [-–] ", title, maxsplit=1)
    if len(parts) == 2:
        return parts[1].strip(), parts[0].strip()
    return title, artist or str(info.get("uploader") or "").removesuffix(" - Topic")


def deno_path():
    if getattr(sys, "frozen", False):
        return str(Path(sys._MEIPASS) / ("deno.exe" if os.name == "nt" else "deno"))
    import deno
    return deno.find_deno_bin()


def ffmpeg(*args):
    import imageio_ffmpeg
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-y", "-loglevel", "error", *args],
                   check=True, creationflags=flags)


def fetch(url, folder, progress):
    """Baja el audio y la portada en formatos que iOS 6 sabe leer (AAC y JPG)."""
    import yt_dlp

    def hook(d):
        total = d.get("total_bytes") or d.get("total_bytes_estimate")
        if d["status"] == "downloading" and total:
            progress(int(d["downloaded_bytes"] * 100 / total))

    with tempfile.TemporaryDirectory() as tmp:
        options = {
            "format": "140/bestaudio[acodec^=mp4a.40.2]/bestaudio",
            "outtmpl": os.path.join(tmp, "audio.%(ext)s"),
            "noplaylist": True, "writethumbnail": True, "quiet": True, "no_warnings": True,
            "noprogress": True, "progress_hooks": [hook],
            "js_runtimes": {"deno": {"path": deno_path()}},
        }
        with yt_dlp.YoutubeDL(options) as y:
            info = y.extract_info(url, download=True)
        files = list(Path(tmp).glob("audio.*"))
        images = [f for f in files if f.suffix in (".jpg", ".jpeg", ".png", ".webp")]
        audio = next(f for f in files if f not in images and f.suffix != ".part")

        song_id = re.sub(r"[^A-Za-z0-9_-]", "", info["id"])[:32]
        codec = ["-c:a", "copy"] if str(info.get("acodec", "")).startswith("mp4a.40.2") else ["-c:a", "aac", "-b:a", "160k"]
        ffmpeg("-i", str(audio), "-vn", *codec, "-movflags", "+faststart", str(folder / f"{song_id}.m4a"))
        if images:
            ffmpeg("-i", str(images[0]), "-vf", "crop='min(iw,ih)':'min(iw,ih)',scale=600:600",
                   "-frames:v", "1", str(folder / f"{song_id}.jpg"))
        title, artist = names(info)
        return {"id": song_id, "title": title, "artist": artist}


class Library:
    def __init__(self, folder, downloader=fetch):
        self.folder = Path(folder)
        self.folder.mkdir(parents=True, exist_ok=True)
        self.downloader = downloader
        self.lock = threading.Lock()
        self.songs = self._read("songs.json", [])
        config = self._read("config.json", {})
        self.code = config.get("code") or f"{random.SystemRandom().randrange(10**6):06d}"
        self._write("config.json", {"code": self.code})
        self.jobs = {}
        self.pending = queue.Queue()
        threading.Thread(target=self._work, daemon=True).start()

    def _read(self, name, default):
        try:
            return json.loads((self.folder / name).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return default

    def _write(self, name, value):
        tmp = self.folder / (name + ".tmp")
        tmp.write_text(json.dumps(value, ensure_ascii=False), encoding="utf-8")
        tmp.replace(self.folder / name)

    def clear(self):
        """Borra las canciones y la lista. Conserva config.json (el código del iPod)."""
        with self.lock:
            for f in self.folder.iterdir():
                if f.suffix in (".m4a", ".jpg") or f.name in ("songs.json", "songs.json.tmp"):
                    try:
                        f.unlink()
                    except OSError:
                        pass
            self.songs = []

    def add(self, url):
        with self.lock:
            job = str(len(self.jobs) + 1)
            self.jobs[job] = {"state": "working", "progress": 0, "url": url}
        self.pending.put(job)
        return job

    def _work(self):
        while True:
            job = self.jobs[self.pending.get()]
            try:
                song = self.downloader(job["url"], self.folder, lambda p: job.update(progress=p))
                with self.lock:
                    self.songs = [s for s in self.songs if s["id"] != song["id"]] + [song]
                    self._write("songs.json", self.songs)
                job.update(state="done", song=song, progress=100)
            except Exception as error:
                lines = str(error).strip().splitlines()
                job.update(state="error", message=lines[-1] if lines else type(error).__name__)


def handler_for(library):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def reply(self, status, body, kind="application/json"):
            if kind == "application/json":
                body = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def route(self):
            u = urlparse(self.path)
            query = {k: v[0] for k, v in parse_qs(u.query).items()}
            if query.get("code") != library.code:
                time.sleep(1)
                self.reply(403, {"error": "Código incorrecto"})
                return None, query
            return u.path.strip("/").split("/"), query

        def do_GET(self):
            path, query = self.route()
            if path is None:
                return
            if path == ["songs"]:
                return self.reply(200, library.songs)
            if path == ["job"] and query.get("id") in library.jobs:
                return self.reply(200, library.jobs[query["id"]])
            if len(path) == 2 and path[0] in ("audio", "cover") and re.fullmatch(r"[A-Za-z0-9_-]{1,32}", path[1]):
                audio = path[0] == "audio"
                file = library.folder / (path[1] + (".m4a" if audio else ".jpg"))
                if file.is_file():
                    return self.reply(200, file.read_bytes(), "audio/mp4" if audio else "image/jpeg")
            self.reply(404, {"error": "No encontrado"})

        def do_POST(self):
            path, _ = self.route()
            if path is None:
                return
            length = min(int(self.headers.get("Content-Length") or 0), 2000)
            url = self.rfile.read(length).decode("utf-8", "replace").strip()
            if path == ["download"] and is_youtube(url):
                return self.reply(200, {"job": library.add(url)})
            self.reply(400, {"error": "Ese no es un link de YouTube"})

    return Handler


def local_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))  # no envía nada: solo elige la placa de red
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def main():
    import tkinter as tk
    from tkinter import messagebox

    if sys.stdout is None:  # el .exe sin consola no tiene dónde escribir
        sys.stdout = sys.stderr = open(os.devnull, "w")

    root = tk.Tk()
    root.title("Mi Música")
    root.geometry("520x460")
    root.configure(bg="#610002", padx=18, pady=14)
    try:
        library = Library(DATA)
        library.clear()  # por si la vez anterior no se cerró bien
        server = ThreadingHTTPServer(("0.0.0.0", PORT), handler_for(library))
    except OSError as error:
        root.withdraw()
        messagebox.showerror("Mi Música", f"No se pudo iniciar (¿ya está abierta?)\n{error}")
        return
    threading.Thread(target=server.serve_forever, daemon=True).start()

    def label(text, size=11):
        tk.Label(root, text=text, bg="#610002", fg="white", font=("", size), anchor="w").pack(fill="x")

    label("Escribí estos datos en Ajustes del iPod:")
    label(f"Dirección: {local_ip()}     Código: {library.code}", 14)
    label("También podés pegar acá un link de YouTube:")
    entry = tk.Entry(root)
    entry.pack(fill="x", pady=4)

    def add(_=None):
        url = entry.get().strip()
        if is_youtube(url):
            library.add(url)
            entry.delete(0, "end")
        else:
            messagebox.showwarning("Mi Música", "Ese no es un link de YouTube")

    entry.bind("<Return>", add)
    tk.Button(root, text="Descargar", command=add).pack(anchor="e")
    listing = tk.Listbox(root, bg="#8f0003", fg="white", highlightthickness=0, borderwidth=0)
    listing.pack(fill="both", expand=True, pady=8)

    def refresh():
        rows = [f"Descargando {j['progress']}%  {j['url']}" if j["state"] == "working"
                else f"Error: {j['message']}" for j in list(library.jobs.values()) if j["state"] != "done"]
        rows += [f"{s['title']}  ·  {s['artist']}" for s in reversed(library.songs)]
        if list(listing.get(0, "end")) != rows:
            listing.delete(0, "end")
            listing.insert("end", *rows)
        root.after(500, refresh)

    def close():
        library.clear()
        root.destroy()

    root.protocol("WM_DELETE_WINDOW", close)
    refresh()
    root.mainloop()


if __name__ == "__main__":
    main()
