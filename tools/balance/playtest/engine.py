"""Launch isolated copies of the project's headless combat systems."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DATA = ROOT / "assets/data"


def executable(override=None):
    for candidate in (override or os.getenv("GODOT"), "godot4", "godot",
                      str(Path.home() / "Desktop/Godot_v4.6.2-stable_win64.exe")):
        if candidate and shutil.which(candidate):
            return str(Path(shutil.which(candidate)).resolve())
        if candidate and candidate == (override or os.getenv("GODOT")):
            raise ValueError(f"Cannot find Godot at {candidate}")
    raise ValueError("Set GODOT or pass --godot with the path to Godot 4.6.2")


def snapshot(folder):
    # Keep the import cache. Never launch the editor or import into the worktree.
    if not (ROOT / ".godot/global_script_class_cache.cfg").exists():
        raise ValueError("Open the project in Godot 4.6.2 once to populate its import cache.")
    project = (ROOT / "project.godot").read_text(encoding="utf8")
    title = 'config/name="Sanctuary Defenders"'
    if title not in project or "config/use_custom_user_dir=true" in project:
        raise ValueError("Check project user directory settings before running the playtest.")
    project = project.replace(title, f'config/name="TDef-Playtest-{folder.name}"')
    # Editor capture tools would instrument every simulated frame.
    project = "\n".join(line for line in project.splitlines() if not line.startswith("_mcp_game_helper="))
    project += "\n[threading]\nworker_pool/max_threads=2\n"
    (folder / "project.godot").write_text(project, encoding="utf8")
    for name in ("src", "addons", "assets", ".godot"):
        shutil.copytree(ROOT / name, folder / name,
                        ignore=shutil.ignore_patterns("shader_cache", "exported", "editor", "source")
                        if name in ("assets", ".godot") else None)
    scripts = folder / HERE.relative_to(ROOT)
    scripts.mkdir(parents=True)
    for path in HERE.glob("*.gd"):
        shutil.copyfile(path, scripts / path.name)


def worker(binary, folder, index, jobs):
    work = folder / f"worker-{index}"
    work.mkdir()
    queue = work / "queue.json"
    output = work / "result.jsonl"
    queue.write_text(json.dumps(dict(jobs=jobs, out=output.as_posix())), encoding="utf8")
    env = dict(os.environ, TDEF_PLAYTEST_QUEUE=str(queue))
    for key in ("APPDATA", "LOCALAPPDATA", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "HOME"):
        env[key] = str(work)
    cmd = [binary, "--headless", "--disable-render-loop", "--fixed-fps", "60",
           "--path", str(folder), "--log-file", str(work / "godot.log"),
           "-s", "res://tools/balance/playtest/bootstrap.gd"]
    proc = subprocess.run(cmd, cwd=work, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          encoding="utf8", errors="replace", timeout=60 + 45 * len(jobs),
                          creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    errors = [line for line in proc.stdout.splitlines()
              if "ERROR:" in line and "root certificate store" not in line]
    if proc.returncode or errors or not output.exists():
        raise RuntimeError(f"Godot worker {index} exited {proc.returncode}\n" +
                           proc.stdout[:2300] + "\n" + "\n".join(errors[:6]))
    rows = [json.loads(line) for line in output.read_text(encoding="utf8").splitlines()]
    if len(rows) != len(jobs) or any(any(row.get(k) != v for k, v in job.items())
                                     for job, row in zip(jobs, rows)):
        raise ValueError("Engine returned incomplete or mismatched jobs")
    return rows


def simulate(binary, jobs, workers):
    with tempfile.TemporaryDirectory(prefix="TDef-sim-") as tmp:
        folder = Path(tmp)
        snapshot(folder)
        print(f"Running {len(jobs)} missions on {workers} worker(s)", flush=True)
        results = [None] * len(jobs)
        with ThreadPoolExecutor(max_workers=workers) as pool:
            futures = [pool.submit(worker, binary, folder, i, jobs[i::workers])
                       for i in range(workers)]
            for i, future in enumerate(futures):
                results[i::workers] = future.result()
        return results
