# What NOVA's ears are made of

- `libsherpa-onnx-c-api.so` – sherpa-onnx 1.12.10 (k2-fsa), Apache License 2.0
- `libonnxruntime.so` – ONNX Runtime (Microsoft), MIT License
- `audio/ears/*` – sherpa-onnx streaming zipformer English model (20M, int8), Apache License 2.0, trained on LibriSpeech (CC BY 4.0)
- `libnova_ears.*.so` – this game's own small bridge, source in `tools/nova_ears/`
