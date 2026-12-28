# Entrypoint for Hugging Face Spaces (Gradio / ZeroGPU SDK with app_file: server.py).
# Runs a minimal Gradio+ZeroGPU app on internal port 7861 so ZeroGPU detects @spaces.GPU,
# while serving the full Plant Doctor FastAPI web app on public port 7860.

import os
import uvicorn

try:
    import gradio as gr
    import spaces

    @spaces.GPU
    def _hf_zerogpu_keep(x=""):
        return x

    with gr.Blocks() as _hf_demo:
        _btn = gr.Button("Ping")
        _out = gr.Textbox()
        _btn.click(_hf_zerogpu_keep, inputs=_out, outputs=_out)

    _hf_demo.launch(server_name="127.0.0.1", server_port=7861, prevent_thread_lock=True, quiet=True)
except Exception:
    pass


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "7860"))
    uvicorn.run("app.main:app", host="0.0.0.0", port=port)
