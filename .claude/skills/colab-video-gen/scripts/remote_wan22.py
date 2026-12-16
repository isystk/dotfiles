# Colab VM 側で実行する。generate.py が先頭に CONFIG を付けて `colab exec` に渡す。
import json
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = "/content/ComfyUI"
OUT = "/content/out"
LOG = "/content/comfy.log"
API = "http://127.0.0.1:8188"
# 更新で突然動かなくならないようリビジョンを固定する。変えたら生成を1回実行して確認する
COMFYUI_COMMIT = "6fe8a34635f29664a0e2b12cc135c4426fe24dda"
BASE = "https://huggingface.co/Comfy-Org"
WAN22 = BASE + "/Wan_2.2_ComfyUI_Repackaged/resolve/5df3a4a3ed0628002308022198249dbbbd045d09/split_files"
WAN21 = BASE + "/Wan_2.1_ComfyUI_repackaged/resolve/d6258323e18f14c60d37899da97ca555f3118259/split_files"
MODELS = {
    "diffusion_models": WAN22 + "/diffusion_models/wan2.2_ti2v_5B_fp16.safetensors",
    "text_encoders": WAN21 + "/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors",
    "vae": WAN22 + "/vae/wan2.2_vae.safetensors",
}


def build_workflow(prompt, negative, width, height, length, steps, seed, prefix):
    def node(cls, **inputs):
        return {"class_type": cls, "inputs": inputs}

    return {
        "unet": node("UNETLoader", unet_name="wan2.2_ti2v_5B_fp16.safetensors", weight_dtype="default"),
        "clip": node("CLIPLoader", clip_name="umt5_xxl_fp8_e4m3fn_scaled.safetensors", type="wan"),
        "vae": node("VAELoader", vae_name="wan2.2_vae.safetensors"),
        "pos": node("CLIPTextEncode", text=prompt, clip=["clip", 0]),
        "neg": node("CLIPTextEncode", text=negative, clip=["clip", 0]),
        "model": node("ModelSamplingSD3", model=["unet", 0], shift=8.0),
        "latent": node("Wan22ImageToVideoLatent", vae=["vae", 0], width=width, height=height,
                       length=length, batch_size=1),
        "sample": node("KSampler", model=["model", 0], positive=["pos", 0], negative=["neg", 0],
                       latent_image=["latent", 0], seed=seed, steps=steps, cfg=5.0,
                       sampler_name="uni_pc", scheduler="simple", denoise=1.0),
        "decode": node("VAEDecode", samples=["sample", 0], vae=["vae", 0]),
        "save": node("SaveImage", images=["decode", 0], filename_prefix=prefix),
    }


def say(message):
    print(message, flush=True)


def run(cmd):
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        say(result.stderr[-3000:])
        raise RuntimeError(f"コマンドが失敗しました: {cmd[0]} {cmd[1]}")


def show_log():
    with open(LOG, errors="replace") as f:
        say("".join(f.readlines()[-40:]))


def setup():
    say(f"ComfyUI を導入中 ({COMFYUI_COMMIT[:8]})")
    # clone --depth 1 は特定コミットを指定できないため、fetch で取得する
    run(["git", "init", "-q", ROOT])
    run(["git", "-C", ROOT, "fetch", "-q", "--depth", "1", "https://github.com/comfyanonymous/ComfyUI", COMFYUI_COMMIT])
    run(["git", "-C", ROOT, "checkout", "-q", "FETCH_HEAD"])
    run([sys.executable, "-m", "pip", "install", "-q", "-r", f"{ROOT}/requirements.txt"])
    for folder, url in MODELS.items():
        name = url.rsplit("/", 1)[1]
        say(f"モデル取得中: {name}")
        run(["wget", "-c", "-nv", "-O", f"{ROOT}/models/{folder}/{name}", url])


def start_server():
    say("ComfyUI を起動中")
    with open(LOG, "w") as log:
        server = subprocess.Popen([sys.executable, "main.py", "--listen", "127.0.0.1"],
                                  cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
    for _ in range(120):
        if server.poll() is not None:
            break
        try:
            urllib.request.urlopen(API + "/system_stats", timeout=10)
            return server
        except OSError:
            time.sleep(2)
    server.kill()
    show_log()
    raise RuntimeError("ComfyUI を起動できませんでした")


def generate(server, workflow):
    request = urllib.request.Request(API + "/prompt", data=json.dumps({"prompt": workflow}).encode(),
                                     headers={"Content-Type": "application/json"})
    try:
        prompt_id = json.load(urllib.request.urlopen(request))["prompt_id"]
    except urllib.error.HTTPError as error:
        raise RuntimeError(error.read().decode())

    start = time.time()
    while True:
        if server.poll() is not None:
            show_log()
            raise RuntimeError("ComfyUI が停止しました(メモリ不足の可能性)")
        history = json.load(urllib.request.urlopen(f"{API}/history/{prompt_id}", timeout=60))
        if prompt_id in history:
            break
        # 出力がないと colab exec がタイムアウトするため、経過を出し続ける
        say(f"  生成中 {int(time.time() - start)}秒")
        time.sleep(20)

    if history[prompt_id]["status"]["status_str"] != "success":
        show_log()
        raise RuntimeError("生成に失敗しました")


def main(config):
    setup()
    server = start_server()
    subprocess.run(["mkdir", "-p", OUT], check=True)
    try:
        for index, prompt in enumerate(config["prompts"]):
            say(f"生成 {index + 1}/{len(config['prompts'])}")
            prefix = f"clip{index}"
            generate(server, build_workflow(
                prompt, config["negative"], config["width"], config["height"], config["length"],
                config["steps"], config["seed"] + index, prefix))
            run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "24", "-pattern_type", "glob",
                 "-i", f"{ROOT}/output/{prefix}_*.png", "-c:v", "libx264", "-pix_fmt", "yuv420p",
                 f"{OUT}/{prefix}.mp4"])
    finally:
        server.kill()


if "CONFIG" in globals():
    main(CONFIG)  # noqa: F821
